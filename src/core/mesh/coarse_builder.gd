class_name CoarseBuilder
extends SurfaceBuilder
## Nimmt dieselben Körper entgegen wie ein [SurfaceBuilder], baut sie aber nur so genau, wie sie
## sich aus großer Entfernung noch unterscheiden lassen. Wer seine Form damit ein zweites Mal
## baut, bekommt eine Fernfassung mit gleichem Umriss und gleichen Farben.

## Abweichung in Metern, die in der Ferne unter einem Bildpunkt bleibt.
const _TOLERANCE: float = 0.05
const _CORNER_TOLERANCE: float = 0.07
## Schmalere Seiten (halbe Kantenlänge) entfallen, das Teil erscheint als Fläche.
const _THIN: float = 0.031
## Auf waagerechte Bretter blickt man flach; ihre Kanten zählen schon ab dieser halben Stärke.
const _THIN_EDGE: float = 0.012
## Kleinere Körper (halbe Länge) und dünnere Stäbe (Radius) entfallen ganz.
const _TINY: float = 0.05
const _TINY_ROD: float = 0.0065

## Das Material zeigt beide Seiten einer Fläche; dann genügt je Platte ein Viereck.
var _is_two_sided: bool


func _init(is_two_sided: bool) -> void:
	_is_two_sided = is_two_sided


func add_box(center: Vector3, basis: Basis, color: Color = Color.WHITE, hidden: int = 0) -> void:
	var lengths: Vector3 = Vector3(basis.x.length(), basis.y.length(), basis.z.length())
	var longest: int = lengths.max_axis_index()
	if lengths[longest] < _TINY:
		return
	var thinnest: int = lengths.min_axis_index()
	var is_bar: bool = lengths.dot(Vector3.ONE) - lengths[longest] - lengths[thinnest] < _THIN
	var is_board: bool = (
		absf(basis[thinnest].y) > 0.9 * lengths[thinnest] and lengths[thinnest] > _THIN_EDGE
	)
	for axis: int in 3:
		var u: int = (axis + 1) % 3
		var v: int = (axis + 2) % 3
		var pair: int = 3 << axis * 2
		var is_narrow: bool = minf(lengths[u], lengths[v]) < _THIN
		if is_narrow and (axis == longest or not is_bar and not is_board):
			hidden |= pair
		elif _is_two_sided and minf(lengths[axis], lengths[thinnest]) < _THIN and hidden & pair == 0:
			hidden |= 2 << axis * 2
		elif basis[axis].y > 0.9 * lengths[axis]:
			hidden |= 2 << axis * 2
		elif basis[axis].y < -0.9 * lengths[axis]:
			hidden |= 1 << axis * 2
	super.add_box(center, basis, color, hidden)


## Dünne Stäbe werden zu zwei gekreuzten Streifen.
func add_tube(
	from: Vector3, to: Vector3, radius_from: float, radius_to: float, sides: int,
	color: Color = Color.WHITE
) -> void:
	var radius: float = maxf(radius_from, radius_to)
	if radius < _TINY_ROD:
		return
	if radius > _THIN * 1.5 or not _is_two_sided:
		super.add_tube(from, to, radius_from, radius_to, round_sides(radius, sides), color)
		return
	add_strips(self, from, to, Vector2(radius_from, radius_to), color)


## Zwei gekreuzte Streifen; [param radii] ist ihre halbe Breite an beiden Enden.
static func add_strips(
	target: SurfaceBuilder, from: Vector3, to: Vector3, radii: Vector2, color: Color
) -> void:
	var axis: Vector3 = (to - from).normalized()
	var side: Vector3 = axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	for across: Vector3 in [side, side.cross(axis)] as Array[Vector3]:
		target.add_quad(
			from - across * radii.x, from + across * radii.x, to + across * radii.y,
			to - across * radii.y, Rect2(0.0, 0.0, 1.0, 1.0), color
		)


func add_polygon(shape: PackedVector2Array, place: Transform3D, color: Color) -> void:
	var extent: Rect2 = Rect2(shape[0], Vector2.ZERO)
	for point: Vector2 in shape:
		extent = extent.expand(point)
	if minf(extent.size.x, extent.size.y) < _THIN or maxf(extent.size.x, extent.size.y) < _TINY * 2.0:
		return
	super.add_polygon(_simplified(shape), place, color)


## So viele Ecken, dass die Sehnen höchstens um die Toleranz nach innen rücken.
func round_sides(radius: float, sides: int) -> int:
	if radius <= _TOLERANCE:
		return mini(sides, 3)
	return clampi(ceili(PI / acos(1.0 - _TOLERANCE / radius)), 3, sides)


## Lässt Ecken weg, die kaum aus der Linie ihrer Nachbarn treten.
static func _simplified(shape: PackedVector2Array) -> PackedVector2Array:
	var result: PackedVector2Array = shape.duplicate()
	var at: int = 0
	while at < result.size() and result.size() > 3:
		var before: Vector2 = result[at - 1]
		var after: Vector2 = result[(at + 1) % result.size()]
		if Geometry2D.get_closest_point_to_segment(result[at], before, after).distance_to(result[at]) < _CORNER_TOLERANCE:
			result.remove_at(at)
		else:
			at += 1
	return result
