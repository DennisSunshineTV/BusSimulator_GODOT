class_name RoofPlan
extends RefCounted
## Zerlegt einen Grundriss in Dachflügel und berechnet deren Dachflächen.
##
## Höhen gelten relativ zur Traufe. Rechtwinklige Grundrisse werden in Rechtecke
## zerlegt, die je ein eigenes Dach tragen; ihre Durchdringung ergibt Kehlen und
## Quergiebel. Andere Grundrisse erhalten ein gemeinsames Dach über ihre Hauptachse.


## Ebenes Stück Dachhaut: Höhe = gradient · Punkt + offset.
class Piece:
	extends RefCounted
	var polygon: PackedVector2Array
	var gradient: Vector2
	var offset: float
	## Richtung und Lage des Firsts; Kanten darauf erhalten keine Stirnseite.
	var ridge_normal: Vector2
	var ridge_offset: float
	var has_ridge: bool = false

	func height_at(point: Vector2) -> float:
		return gradient.dot(point) + offset

	func is_on_ridge(point: Vector2) -> bool:
		return has_ridge and absf(ridge_normal.dot(point) - ridge_offset) < 0.02


class Wing:
	extends RefCounted
	var center: Vector2
	## Firstrichtung.
	var axis: Vector2
	var half_length: float
	var half_width: float
	var rise: float
	var hipped: bool = false
	## Ende in Richtung -axis / +axis liegt in einem anderen Flügel.
	var start_inside: bool = false
	var end_inside: bool = false

	func across() -> Vector2:
		return Vector2(-axis.y, axis.x)

	func point(along: float, side: float) -> Vector2:
		return center + axis * along + across() * side

	func height_at(place: Vector2) -> float:
		return rise * (1.0 - absf((place - center).dot(across())) / half_width)

	## Umriss gegen den Uhrzeigersinn, wie bei Grundrissen.
	func ring() -> PackedVector2Array:
		return [
			point(-half_length, half_width), point(half_length, half_width),
			point(half_length, -half_width), point(-half_length, -half_width)
		]


const _MAX_RECTILINEAR_CORNERS: int = 18
const _MAX_SKEW: float = 0.16
## Schmalere Anbauten bekommen ein Flachdach.
const _MIN_WING: float = 2.4
const _MAX_WINGS: int = 5

## Ausgerichteter Grundriss; die Wände müssen diesen verwenden.
var ring: PackedVector2Array
var pieces: Array[Piece] = []
var wings: Array[Wing] = []
## Flache Restflächen auf Traufhöhe.
var flat_areas: Array[PackedVector2Array] = []
## Giebeldreiecke: Fußpunkte links/rechts und Höhen (von außen gesehen).
var gables: Array[PackedVector3Array] = []

var _axis: Vector2
var _shape: WorldTypes.RoofShape
var _slope: float
var _max_rise: float
var _eave: float
var _verge: float


static func create(
	footprint: PackedVector2Array, shape: WorldTypes.RoofShape, slope: float, max_rise: float,
	eave: float, verge: float
) -> RoofPlan:
	var plan: RoofPlan = RoofPlan.new()
	# Eine Kopie, denn die Weltdaten werden von mehreren Threads zugleich gelesen.
	plan.ring = footprint.duplicate()
	plan._shape = shape
	plan._slope = slope
	plan._max_rise = max_rise
	plan._eave = eave
	plan._verge = verge
	plan._axis = plan._main_axis()
	var squared: bool = plan._square_up()
	if shape == WorldTypes.RoofShape.FLAT:
		plan.flat_areas.append(plan.ring)
	elif shape == WorldTypes.RoofShape.SHED:
		plan._build_shed()
	elif squared:
		plan._split_wings()
		for wing: Wing in plan.wings:
			plan._build_wing(wing)
	else:
		plan._build_common_roof()
	return plan


## Grundriss mit exakt rechten Winkeln, sofern er fast rechtwinklig ist.
static func square_footprint(footprint: PackedVector2Array) -> PackedVector2Array:
	var plan: RoofPlan = RoofPlan.new()
	plan.ring = footprint.duplicate()
	plan._axis = plan._main_axis()
	plan._square_up()
	return plan.ring


## Kantenrichtung, in der das umschließende Rechteck am kleinsten ist.
func _main_axis() -> Vector2:
	var best: Vector2 = Vector2.RIGHT
	var smallest: float = INF
	for index: int in ring.size():
		var axis: Vector2 = (ring[index] - ring[index - 1]).normalized()
		var box: Rect2 = _extent(ring, axis)
		if box.get_area() < smallest - 0.01:
			smallest = box.get_area()
			best = axis if box.size.x >= box.size.y else Vector2(-axis.y, axis.x)
	return best


## Umschließendes Rechteck im gedrehten System (x = axis, y = quer dazu).
static func _extent(points: PackedVector2Array, axis: Vector2) -> Rect2:
	var across: Vector2 = Vector2(-axis.y, axis.x)
	var box: Rect2 = Rect2(Vector2(points[0].dot(axis), points[0].dot(across)), Vector2.ZERO)
	for point: Vector2 in points:
		box = box.expand(Vector2(point.dot(axis), point.dot(across)))
	return box


func _to_world(local: Vector2) -> Vector2:
	return _axis * local.x + Vector2(-_axis.y, _axis.x) * local.y


## Richtet fast rechtwinklige Grundrisse exakt aus. [code]false[/code], wenn die Form
## nicht rechtwinklig ist.
func _square_up() -> bool:
	var count: int = ring.size()
	if count > _MAX_RECTILINEAR_CORNERS or count < 4 or count % 2 == 1:
		return false
	var across: Vector2 = Vector2(-_axis.y, _axis.x)
	var local: PackedVector2Array = []
	for point: Vector2 in ring:
		local.append(Vector2(point.dot(_axis), point.dot(across)))
	var lengthwise: bool = false
	var result: PackedVector2Array = local.duplicate()
	for index: int in count:
		var a: Vector2 = local[index]
		var b: Vector2 = local[(index + 1) % count]
		var direction: Vector2 = (b - a).abs().normalized()
		var runs_along: bool = direction.x > direction.y
		if minf(direction.x, direction.y) > _MAX_SKEW or (index > 0 and runs_along == lengthwise):
			return false
		lengthwise = runs_along
		var next: int = (index + 1) % count
		if runs_along:
			result[index].y = (a.y + b.y) * 0.5
			result[next].y = result[index].y
		else:
			result[index].x = (a.x + b.x) * 0.5
			result[next].x = result[index].x
	for index: int in count:
		ring[index] = _to_world(result[index])
	return true


func _split_wings() -> void:
	var local: PackedVector2Array = []
	var columns: PackedFloat32Array = []
	var rows: PackedFloat32Array = []
	for point: Vector2 in ring:
		var place: Vector2 = Vector2(point.dot(_axis), point.dot(Vector2(-_axis.y, _axis.x)))
		local.append(place)
		_insert(columns, place.x)
		_insert(rows, place.y)
	var size: Vector2i = Vector2i(columns.size() - 1, rows.size() - 1)
	var inside: Dictionary[Vector2i, bool] = {}
	for x: int in size.x:
		for y: int in size.y:
			var middle: Vector2 = Vector2(
				columns[x] + columns[x + 1], rows[y] + rows[y + 1]
			) * 0.5
			if Geometry2D.is_point_in_polygon(middle, local):
				inside[Vector2i(x, y)] = true
	var open: Dictionary[Vector2i, bool] = inside.duplicate()
	var main: Rect2 = Rect2()
	while not open.is_empty():
		var cells: Rect2i = _largest_block(inside, open, columns, rows)
		var box: Rect2 = _cells_to_box(cells, columns, rows)
		for x: int in range(cells.position.x, cells.end.x):
			for y: int in range(cells.position.y, cells.end.y):
				open.erase(Vector2i(x, y))
		if not wings.is_empty() and (
			minf(box.size.x, box.size.y) < _MIN_WING or wings.size() >= _MAX_WINGS
		):
			flat_areas.append(_box_ring(box))
		elif wings.is_empty():
			main = box
			_add_wing(box, box.size.x >= box.size.y, Vector2.ZERO)
		else:
			_add_side_wing(main, box)


## Größtes gefülltes Rechteck, das mindestens eine noch offene Zelle enthält.
static func _largest_block(
	inside: Dictionary[Vector2i, bool], open: Dictionary[Vector2i, bool],
	columns: PackedFloat32Array, rows: PackedFloat32Array
) -> Rect2i:
	var best: Rect2i = Rect2i()
	var best_area: float = 0.0
	for start: Vector2i in inside:
		var height_limit: int = rows.size() - 1
		var x: int = start.x
		while x < columns.size() - 1 and inside.has(Vector2i(x, start.y)):
			var y: int = start.y
			while y < height_limit and inside.has(Vector2i(x, y)):
				y += 1
			height_limit = y
			var block: Rect2i = Rect2i(start, Vector2i(x + 1, height_limit) - start)
			var area: float = _cells_to_box(block, columns, rows).get_area()
			if area > best_area and _touches(block, open):
				best_area = area
				best = block
			x += 1
	return best


static func _touches(block: Rect2i, open: Dictionary[Vector2i, bool]) -> bool:
	for cell: Vector2i in open:
		if block.has_point(cell):
			return true
	return false


static func _cells_to_box(
	cells: Rect2i, columns: PackedFloat32Array, rows: PackedFloat32Array
) -> Rect2:
	var low: Vector2 = Vector2(columns[cells.position.x], rows[cells.position.y])
	return Rect2(low, Vector2(columns[cells.end.x], rows[cells.end.y]) - low)


static func _insert(values: PackedFloat32Array, value: float) -> void:
	for index: int in values.size():
		if absf(values[index] - value) < 0.02:
			return
		if values[index] > value:
			values.insert(index, value)
			return
	values.append(value)


func _box_ring(box: Rect2) -> PackedVector2Array:
	return [
		_to_world(box.position), _to_world(Vector2(box.end.x, box.position.y)),
		_to_world(box.end), _to_world(Vector2(box.position.x, box.end.y))
	]


## Seitenflügel laufen quer in den Hauptflügel hinein und enden unter dessen First.
func _add_side_wing(main: Rect2, box: Rect2) -> void:
	var before: Vector2 = main.position - box.position
	var after: Vector2 = box.end - main.end
	var sideways: bool = maxf(before.y, after.y) > maxf(before.x, after.x)
	var inside: Vector2 = Vector2.ZERO
	var axis: int = 1 if sideways else 0
	var middle: float = main.get_center()[axis]
	if before[axis] > 0.05 and after[axis] <= 0.05 and box.end[axis] > middle:
		box.size[axis] = middle - box.position[axis]
		inside.y = 1.0
	elif after[axis] > 0.05 and before[axis] <= 0.05 and box.position[axis] < middle:
		box.size[axis] = box.end[axis] - middle
		box.position[axis] = middle
		inside.x = 1.0
	_add_wing(box, not sideways, inside)


func _add_wing(box: Rect2, lengthwise: bool, inside: Vector2) -> void:
	var wing: Wing = Wing.new()
	wing.center = _to_world(box.get_center())
	wing.axis = _axis if lengthwise else Vector2(-_axis.y, _axis.x)
	wing.half_length = (box.size.x if lengthwise else box.size.y) * 0.5
	wing.half_width = (box.size.y if lengthwise else box.size.x) * 0.5
	wing.rise = minf(wing.half_width * _slope, _max_rise)
	if not wings.is_empty():
		wing.rise = minf(wing.rise, wings[0].rise - 0.2)
	wing.hipped = _shape == WorldTypes.RoofShape.HIPPED and inside == Vector2.ZERO
	wing.start_inside = inside.x > 0.0
	wing.end_inside = inside.y > 0.0
	wings.append(wing)


func _build_wing(wing: Wing) -> void:
	var slope: float = wing.rise / wing.half_width
	var side_reach: float = wing.half_width + _eave
	var low: float = -wing.half_length - (0.0 if wing.start_inside else _verge)
	var high: float = wing.half_length + (0.0 if wing.end_inside else _verge)
	if wing.hipped and wing.half_length >= wing.half_width * 0.98:
		_build_hips(wing, slope)
		return
	for side: float in [-1.0, 1.0] as Array[float]:
		_add_piece(
			[
				wing.point(low, 0.0), wing.point(high, 0.0),
				wing.point(high, side * side_reach), wing.point(low, side * side_reach)
			],
			wing.across() * -side * slope, wing.center, wing.rise, true
		)
	_add_gables(wing.ring(), wing.height_at, wing.center, wing.across())


func _build_hips(wing: Wing, slope: float) -> void:
	var ridge: float = maxf(wing.half_length - wing.half_width, 0.0)
	var reach: Vector2 = Vector2(wing.half_length + _eave, wing.half_width + _eave)
	var a: Vector2 = wing.point(-ridge, 0.0)
	var b: Vector2 = wing.point(ridge, 0.0)
	for side: float in [-1.0, 1.0] as Array[float]:
		_add_piece(
			[a, b, wing.point(reach.x, side * reach.y), wing.point(-reach.x, side * reach.y)],
			wing.across() * -side * slope, wing.center, wing.rise, true
		)
		_add_piece(
			[
				wing.point(side * ridge, 0.0), wing.point(side * reach.x, reach.y),
				wing.point(side * reach.x, -reach.y)
			],
			wing.axis * -side * slope, wing.point(side * ridge, 0.0), wing.rise, false
		)


## Satteldach über einen beliebigen Grundriss, First in der Mitte der Hauptachse.
func _build_common_roof() -> void:
	var box: Rect2 = _extent(ring, _axis)
	var wing: Wing = Wing.new()
	wing.center = _to_world(box.get_center())
	wing.axis = _axis
	wing.half_length = box.size.x * 0.5
	wing.half_width = box.size.y * 0.5
	wing.rise = minf(wing.half_width * _slope, _max_rise)
	wings.append(wing)
	var slope: float = wing.rise / wing.half_width
	var reach: float = wing.half_length + 5.0
	for grown: PackedVector2Array in Geometry2D.offset_polygon(ring, _verge, Geometry2D.JOIN_MITER):
		for side: float in [-1.0, 1.0] as Array[float]:
			var half: PackedVector2Array = [
				wing.point(-reach, 0.0), wing.point(reach, 0.0),
				wing.point(reach, side * reach * 2.0), wing.point(-reach, side * reach * 2.0)
			]
			for part: PackedVector2Array in Geometry2D.intersect_polygons(grown, half):
				_add_piece(part, wing.across() * -side * slope, wing.center, wing.rise, true)
	_add_gables(ring, wing.height_at, wing.center, wing.across())


func _build_shed() -> void:
	var box: Rect2 = _extent(ring, _axis)
	var wing: Wing = Wing.new()
	wing.center = _to_world(box.get_center())
	wing.axis = _axis
	wing.half_length = box.size.x * 0.5
	wing.half_width = box.size.y * 0.5
	wing.rise = minf(box.size.y * minf(_slope, 0.18), 2.0)
	wings.append(wing)
	var slope: float = wing.rise / box.size.y
	var height: Callable = func(place: Vector2) -> float:
		return slope * ((place - wing.center).dot(wing.across()) + wing.half_width)
	for grown: PackedVector2Array in Geometry2D.offset_polygon(
		ring, _verge, Geometry2D.JOIN_MITER
	):
		_add_piece(grown, wing.across() * slope, wing.center, wing.rise * 0.5, false)
	_add_gables(ring, height, wing.center, Vector2.ZERO)


func _add_piece(
	polygon: PackedVector2Array, gradient: Vector2, at: Vector2, height: float, has_ridge: bool
) -> void:
	var piece: Piece = Piece.new()
	piece.polygon = polygon
	piece.gradient = gradient
	piece.offset = height - gradient.dot(at)
	piece.has_ridge = has_ridge
	piece.ridge_normal = gradient.normalized()
	piece.ridge_offset = piece.ridge_normal.dot(at)
	pieces.append(piece)


## Wandflächen zwischen Traufhöhe und Dachunterseite.
func _add_gables(
	outline: PackedVector2Array, height: Callable, center: Vector2, across: Vector2
) -> void:
	for index: int in outline.size():
		var a: Vector2 = outline[index]
		var b: Vector2 = outline[(index + 1) % outline.size()]
		var stops: PackedVector2Array = [a, b]
		var side_a: float = (a - center).dot(across)
		var side_b: float = (b - center).dot(across)
		if side_a * side_b < -0.0001:
			stops.insert(1, a.lerp(b, side_a / (side_a - side_b)))
		var top: PackedVector3Array = []
		var highest: float = 0.0
		for stop: Vector2 in stops:
			var level: float = height.call(stop)
			highest = maxf(highest, level)
			top.append(Vector3(stop.x, maxf(level, 0.0), stop.y))
		if highest > 0.03:
			gables.append(top)
