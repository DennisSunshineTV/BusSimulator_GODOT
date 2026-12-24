class_name RoofOutline
extends RefCounted
## Bereitet einen Grundriss für das Dach vor: richtet fast rechte Winkel aus, trennt Strebepfeiler ab,
## glättet kleine Versprünge und erkennt den Bogen einer Apsis.

const _MAX_RECTILINEAR_CORNERS: int = 18
const _MAX_SKEW: float = 0.16
## Schmalere Vorsprünge enden unter der Traufe, statt das Dach auszufransen.
const _NARROW: float = 1.7
## Über flachere Versprünge der Wand läuft die Traufe gerade hinweg.
const _SHALLOW: float = 0.75

## Umriss der Wände.
var ring: PackedVector2Array
var axis: Vector2
## Ob alle Ecken rechtwinklig sind.
var is_square: bool = false
## Abgetrennte Vorsprünge wie Strebepfeiler.
var stubs: Array[PackedVector2Array] = []
## Eckpunkte einer runden oder vieleckigen Apsis, leer ohne.
var apse: PackedVector2Array = []
## Rundum gleichmäßig geknickt, etwa ein Behälter.
var is_round: bool = false


static func of(footprint: PackedVector2Array) -> RoofOutline:
	var outline: RoofOutline = RoofOutline.new()
	# Eine Kopie, denn die Weltdaten werden von mehreren Threads zugleich gelesen.
	outline.ring = footprint.duplicate()
	outline.axis = main_axis(outline.ring)
	outline.is_square = outline._square_up()
	if outline.is_square or footprint.size() <= 6:
		return outline
	outline._cut_stubs()
	outline.axis = main_axis(outline.ring)
	outline.is_square = outline._square_up()
	if not outline.is_square:
		outline._find_apse()
	return outline


## Grundriss mit exakt rechten Winkeln, sofern er fast rechtwinklig ist.
static func square_footprint(footprint: PackedVector2Array) -> PackedVector2Array:
	var outline: RoofOutline = RoofOutline.new()
	outline.ring = footprint.duplicate()
	outline.axis = main_axis(outline.ring)
	outline._square_up()
	return outline.ring


## Kantenrichtung, in der das umschließende Rechteck am kleinsten ist.
static func main_axis(points: PackedVector2Array) -> Vector2:
	var best: Vector2 = Vector2.RIGHT
	var smallest: float = INF
	for index: int in points.size():
		var along: Vector2 = (points[index] - points[index - 1]).normalized()
		var box: Rect2 = extent(points, along)
		if box.get_area() < smallest - 0.01:
			smallest = box.get_area()
			best = along if box.size.x >= box.size.y else Vector2(-along.y, along.x)
	return best


## Punkte im gedrehten System (x = along, y = quer dazu).
static func to_local(points: PackedVector2Array, along: Vector2) -> PackedVector2Array:
	var result: PackedVector2Array = []
	for point: Vector2 in points:
		result.append(Vector2(point.dot(along), point.dot(Vector2(-along.y, along.x))))
	return result


## Umschließendes Rechteck im gedrehten System.
static func extent(points: PackedVector2Array, along: Vector2) -> Rect2:
	var local: PackedVector2Array = to_local(points, along)
	var box: Rect2 = Rect2(local[0], Vector2.ZERO)
	for point: Vector2 in local:
		box = box.expand(point)
	return box


## Richtet fast rechtwinklige Grundrisse exakt aus. [code]false[/code], wenn die Form
## nicht rechtwinklig ist.
func _square_up() -> bool:
	var count: int = ring.size()
	if count > _MAX_RECTILINEAR_CORNERS or count < 4 or count % 2 == 1:
		return false
	var local: PackedVector2Array = to_local(ring, axis)
	var lengthwise: bool = false
	var result: PackedVector2Array = local.duplicate()
	for index: int in count:
		var next: int = (index + 1) % count
		var a: Vector2 = local[index]
		var b: Vector2 = local[next]
		var direction: Vector2 = (b - a).abs().normalized()
		var runs_along: bool = direction.x > direction.y
		if minf(direction.x, direction.y) > _MAX_SKEW or (index > 0 and runs_along == lengthwise):
			return false
		lengthwise = runs_along
		if runs_along:
			result[index].y = (a.y + b.y) * 0.5
			result[next].y = result[index].y
		else:
			result[index].x = (a.x + b.x) * 0.5
			result[next].x = result[index].x
	for index: int in count:
		ring[index] = axis * result[index].x + Vector2(-axis.y, axis.x) * result[index].y
	return true


## Schrumpfen und wieder Wachsen lässt alles verschwinden, was schmaler als [constant _NARROW] ist.
func _cut_stubs() -> void:
	const LEAST_AREA: float = 0.12
	var shrunk: Array[PackedVector2Array] = Polygons.offset(ring, -_NARROW * 0.5)
	if shrunk.size() != 1:
		return
	var grown: Array[PackedVector2Array] = Polygons.offset(shrunk[0], _NARROW * 0.5)
	if grown.size() != 1:
		return
	var core: PackedVector2Array = _straightened(grown[0])
	if core.size() < 4:
		return
	if Polygons.is_clockwise(core) != Polygons.is_clockwise(ring):
		core.reverse()
	for rest: PackedVector2Array in Polygons.clip(ring, core):
		if Polygons.area(rest) > LEAST_AREA:
			stubs.append(rest)
	ring = core


## Ohne Punkte, die auf der Verbindung ihrer Nachbarn liegen.
static func _straightened(points: PackedVector2Array) -> PackedVector2Array:
	const STRAIGHT: float = 0.07
	var result: PackedVector2Array = points.duplicate()
	var index: int = 0
	while index < result.size() and result.size() > 4:
		var before: Vector2 = result[index - 1]
		var after: Vector2 = result[(index + 1) % result.size()]
		if Geometry2D.get_closest_point_to_segment(result[index], before, after).distance_to(result[index]) < STRAIGHT:
			result.remove_at(index)
			index = maxi(index - 1, 0)
		else:
			index += 1
	return result


## Sucht mindestens drei gleichmäßige Knicke hintereinander, die zusammen fast wenden.
func _find_apse() -> void:
	const GENTLE: Vector2 = Vector2(0.25, 1.2)
	const LONGEST_SIDE: float = 5.5
	const LEAST_TURN: float = 2.0
	var count: int = ring.size()
	var sense: float = -1.0 if Polygons.is_clockwise(ring) else 1.0
	for first: int in count:
		var turned: float = 0.0
		var length: int = 0
		while length < count - 3:
			var at: int = (first + length + 1) % count
			var before: Vector2 = ring[at] - ring[(at + count - 1) % count]
			var after: Vector2 = ring[(at + 1) % count] - ring[at]
			var turn: float = before.angle_to(after) * sense
			if turn < GENTLE.x or turn > GENTLE.y or before.length() > LONGEST_SIDE:
				break
			turned += turn
			length += 1
		if length < 3 or turned < LEAST_TURN or length <= apse.size() - 2:
			continue
		apse.clear()
		for step: int in length + 2:
			apse.append(ring[(first + step) % count])
	is_round = count >= 8 and apse.size() >= count - 1


## Umriss, dem die Traufe folgt: ohne Apsis und über kleine Rücksprünge der Wand hinweg.
func cover() -> PackedVector2Array:
	var result: PackedVector2Array = []
	for point: Vector2 in ring:
		if apse.is_empty() or point == apse[0] or point == apse[-1] or point not in apse:
			result.append(point)
	var outward: float = -1.0 if Polygons.is_clockwise(result) else 1.0
	var index: int = 0
	while index < result.size() and result.size() > 4:
		var count: int = result.size()
		var a: Vector2 = result[index]
		var b: Vector2 = result[(index + 1) % count]
		var before: Vector2 = a - result[index - 1]
		var after: Vector2 = result[(index + 2) % count] - b
		var is_step: bool = (
			a.distance_to(b) < _SHALLOW and before.normalized().dot(after.normalized()) > 0.97
		)
		if not is_step:
			index += 1
			continue
		# Die zurückliegende Seite rückt in die Flucht der vorderen.
		if before.cross(b - a) * outward > 0.0:
			result[(index + 2) % count] += a - b
		else:
			result[index - 1] += b - a
		result.remove_at(index)
		if index < result.size():
			result.remove_at(index)
		else:
			result.remove_at(0)
		index = 0
	return _straightened(result)
