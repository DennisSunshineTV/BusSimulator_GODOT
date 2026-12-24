class_name RoofPlan
extends RefCounted
## Zerlegt einen Grundriss in Dachflügel und berechnet deren Dachflächen.
##
## Höhen gelten relativ zur Traufe. Rechtwinklige Grundrisse werden in Rechtecke
## zerlegt, die je ein eigenes Dach tragen; ihre Durchdringung ergibt Kehlen und
## Quergiebel. Andere Grundrisse erhalten ein gemeinsames Dach über ihre Hauptachse.


## Schmalere Anbauten bekommen ein Flachdach.
const _MIN_WING: float = 2.4
const _MAX_WINGS: int = 5

## Ausgerichteter Grundriss; die Wände müssen diesen verwenden.
var ring: PackedVector2Array
var pieces: Array[RoofPiece] = []
var wings: Array[RoofWing] = []
## Strebepfeiler und andere schmale Vorsprünge, niedriger als die Traufe.
var stubs: Array[PackedVector2Array] = []
## Flache Restflächen auf Traufhöhe.
var flat_areas: Array[PackedVector2Array] = []
## Giebeldreiecke: Fußpunkte links/rechts und Höhen (von außen gesehen).
var gables: Array[PackedVector3Array] = []

var _axis: Vector2
## Hauptflügel im Achsensystem des Dachs.
var _main: Rect2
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
	var outline: RoofOutline = RoofOutline.of(footprint)
	plan.ring = outline.ring
	plan.stubs = outline.stubs
	plan._shape = shape
	plan._slope = slope
	plan._max_rise = max_rise
	plan._eave = eave
	plan._verge = verge
	plan._axis = outline.axis
	if shape == WorldTypes.RoofShape.FLAT:
		plan.flat_areas.append(plan.ring)
	elif shape == WorldTypes.RoofShape.SHED:
		plan._build_shed()
	elif outline.is_square:
		plan._build_wings()
	elif outline.is_round:
		plan._build_cone()
	elif plan._is_compact():
		plan._build_common_roof()
	else:
		plan._build_rough_wings(outline)
	return plan


## Ob ein einziges Satteldach den Grundriss fast ausfüllt.
func _is_compact() -> bool:
	const FILL: float = 0.84
	return ring.size() <= 8 and Polygons.area(ring) > FILL * RoofOutline.extent(ring, _axis).get_area()


func _to_world(local: Vector2) -> Vector2:
	return _axis * local.x + Vector2(-_axis.y, _axis.x) * local.y


## Je Rechteck ein Flügel; zu schmale Reste werden flach.
func _build_wings() -> void:
	for box: Rect2 in RoofSplitter.split(RoofOutline.to_local(ring, _axis), 0.02):
		if not _add_box(box):
			flat_areas.append(_box_ring(box))
	for wing: RoofWing in wings:
		if _build_wing(wing):
			_add_gables(wing.ring(), wing.height_at, wing.center, wing.across())


## Schiefer oder stark gegliederter Bau: Flügel über den größten Rechtecken, die Dachflächen am
## Umriss beschnitten. Die Wände wachsen bis unter das Dach.
func _build_rough_wings(outline: RoofOutline) -> void:
	const FLUSH: float = 1.0
	var cover: PackedVector2Array = outline.cover()
	for box: Rect2 in RoofSplitter.split(RoofOutline.to_local(cover, _axis), FLUSH):
		_add_box(box)
	for wing: RoofWing in wings:
		_build_wing(wing)
	var whole: Array[RoofPiece] = pieces
	pieces = []
	for limit: PackedVector2Array in Polygons.offset(cover, maxf(_eave, _verge)):
		for piece: RoofPiece in whole:
			for part: PackedVector2Array in Polygons.intersect(piece.polygon, limit):
				pieces.append(piece.with_outline(part))
	var rest: Array[PackedVector2Array] = [cover]
	for wing: RoofWing in wings:
		var left: Array[PackedVector2Array] = []
		for area: PackedVector2Array in rest:
			left.append_array(Polygons.clip(area, wing.ring()))
		rest = left
	flat_areas.append_array(rest)
	if not outline.apse.is_empty():
		_build_apse(outline.apse)
	_close_walls()
	for wing: RoofWing in wings:
		_close_inner_ends(wing)


## Giebel über dem Inneren des Baus, wo keine Außenwand bis unter das Dach reicht.
func _close_inner_ends(wing: RoofWing) -> void:
	const BESIDE_WALL: float = 0.6
	if wing.has_hips():
		return
	for end: float in [-1.0, 1.0] as Array[float]:
		var middle: Vector2 = wing.point(wing.half_length * end, 0.0)
		var is_inside: bool = wing.start_inside if end < 0.0 else wing.end_inside
		if is_inside or not Geometry2D.is_point_in_polygon(middle, ring):
			continue
		var has_wall: bool = false
		for index: int in ring.size():
			var a: Vector2 = ring[index - 1]
			var b: Vector2 = ring[index]
			var distance: float = Geometry2D.get_closest_point_to_segment(middle, a, b).distance_to(middle)
			var is_parallel: bool = absf(a.direction_to(b).dot(wing.across())) > 0.97
			has_wall = has_wall or is_parallel and distance < BESIDE_WALL
		if not has_wall:
			var left: Vector2 = wing.point(wing.half_length * end, -wing.half_width * end)
			var right: Vector2 = wing.point(wing.half_length * end, wing.half_width * end)
			gables.append(PackedVector3Array([
				Vector3(right.x, 0.0, right.y), Vector3(middle.x, wing.rise, middle.y),
				Vector3(left.x, 0.0, left.y)
			]))


## Halbes Zeltdach: Jede Seite steigt von ihrer Traufe zur Mitte der Sehne an.
func _build_apse(arc: PackedVector2Array) -> void:
	var tip: Vector2 = (arc[0] + arc[-1]) * 0.5
	var depth: float = 0.0
	for corner: Vector2 in arc:
		depth = maxf(depth, corner.distance_to(tip))
	_build_tent(arc, tip, minf(depth * _slope, wings[0].rise * 0.8))


## Flacher Kegel über einem runden Behälter.
func _build_cone() -> void:
	const FLAT_SLOPE: float = 0.3
	var box: Rect2 = RoofOutline.extent(ring, _axis)
	var closed: PackedVector2Array = ring.duplicate()
	closed.append(ring[0])
	_build_tent(closed, _to_world(box.get_center()), box.size.y * 0.5 * FLAT_SLOPE)


## Dreiecke von jeder Seite eines Linienzugs hinauf zur Spitze.
func _build_tent(arc: PackedVector2Array, tip: Vector2, height: float) -> void:
	var last: int = arc.size() - 2
	var is_closed: bool = arc[0] == arc[-1]
	var inward: PackedVector2Array = []
	for index: int in last + 1:
		var normal: Vector2 = (arc[index + 1] - arc[index]).orthogonal().normalized()
		inward.append(normal if (tip - arc[index]).dot(normal) > 0.0 else -normal)
	for index: int in last + 1:
		var normal: Vector2 = inward[index]
		var distance: float = (tip - arc[index]).dot(normal)
		if distance < 0.3:
			continue
		# An gemeinsamen Ecken treffen sich die Überstände auf der Winkelhalbierenden.
		var before: Vector2 = inward[index - 1] if index > 0 or is_closed else normal
		var after: Vector2 = inward[(index + 1) % (last + 1)] if index < last or is_closed else normal
		pieces.append(RoofPiece.create(
			[
				tip, arc[index] - (before + normal) / (1.0 + before.dot(normal)) * _eave,
				arc[index + 1] - (after + normal) / (1.0 + after.dot(normal)) * _eave
			],
			normal * height / distance, tip, height, false
		))


## Ergänzt einen Flügel; [code]false[/code], wenn das Rechteck dafür zu schmal ist.
func _add_box(box: Rect2) -> bool:
	if wings.is_empty():
		_main = box
		_add_wing(box, box.size.x >= box.size.y, Vector2.ZERO)
		return true
	if minf(box.size.x, box.size.y) < _MIN_WING or wings.size() >= _MAX_WINGS:
		return false
	_add_side_wing(box)
	return true


func _box_ring(box: Rect2) -> PackedVector2Array:
	return [
		_to_world(box.position), _to_world(Vector2(box.end.x, box.position.y)),
		_to_world(box.end), _to_world(Vector2(box.position.x, box.end.y))
	]


## Seitenflügel laufen quer in den Hauptflügel hinein und enden unter dessen First.
func _add_side_wing(box: Rect2) -> void:
	var before: Vector2 = _main.position - box.position
	var after: Vector2 = box.end - _main.end
	var sideways: bool = maxf(before.y, after.y) > maxf(before.x, after.x)
	var inside: Vector2 = Vector2.ZERO
	var axis: int = 1 if sideways else 0
	var middle: float = _main.get_center()[axis]
	if before[axis] > 0.05 and after[axis] <= 0.05 and box.end[axis] > middle:
		box.size[axis] = middle - box.position[axis]
		inside.y = 1.0
	elif after[axis] > 0.05 and before[axis] <= 0.05 and box.position[axis] < middle:
		box.size[axis] = box.end[axis] - middle
		box.position[axis] = middle
		inside.x = 1.0
	_add_wing(box, not sideways, inside)


func _add_wing(box: Rect2, lengthwise: bool, inside: Vector2) -> void:
	var wing: RoofWing = RoofWing.new()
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


## [code]true[/code], wenn an den Enden Giebel offen bleiben.
func _build_wing(wing: RoofWing) -> bool:
	var slope: float = wing.rise / wing.half_width
	var side_reach: float = wing.half_width + _eave
	var low: float = -wing.half_length - (0.0 if wing.start_inside else _verge)
	var high: float = wing.half_length + (0.0 if wing.end_inside else _verge)
	if wing.has_hips():
		_build_hips(wing, slope)
		return false
	for side: float in [-1.0, 1.0] as Array[float]:
		_add_piece(
			[
				wing.point(low, 0.0), wing.point(high, 0.0),
				wing.point(high, side * side_reach), wing.point(low, side * side_reach)
			],
			wing.across() * -side * slope, wing.center, wing.rise, true
		)
	return true


func _build_hips(wing: RoofWing, slope: float) -> void:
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
	var box: Rect2 = RoofOutline.extent(ring, _axis)
	var wing: RoofWing = RoofWing.new()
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
	var box: Rect2 = RoofOutline.extent(ring, _axis)
	var wing: RoofWing = RoofWing.new()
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
	pieces.append(RoofPiece.create(polygon, gradient, at, height, has_ridge))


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


## Wie [method _add_gables] für Wände, über denen mehrere Flügel zusammentreffen.
func _close_walls() -> void:
	const STEP: float = 0.6
	for index: int in ring.size():
		var a: Vector2 = ring[index]
		var b: Vector2 = ring[(index + 1) % ring.size()]
		var steps: int = maxi(1, ceili(a.distance_to(b) / STEP))
		var stops: PackedFloat32Array = []
		for step: int in steps + 1:
			stops.append(step / float(steps))
		for wing: RoofWing in wings:
			var side_a: float = (a - wing.center).dot(wing.across())
			var side_b: float = (b - wing.center).dot(wing.across())
			if side_a * side_b < -0.0001:
				stops.append(side_a / (side_a - side_b))
		stops.sort()
		var top: PackedVector3Array = []
		var highest: float = 0.0
		for share: float in stops:
			var place: Vector2 = a.lerp(b, share)
			var level: float = _height_over(place)
			highest = maxf(highest, level)
			# Punkte auf einer Geraden sind überflüssig; ein Giebel behält so genau drei.
			var stop: Vector3 = Vector3(place.x, level, place.y)
			while top.size() > 1 and _is_between(top[-2], top[-1], stop):
				top.remove_at(top.size() - 1)
			top.append(stop)
		if highest > 0.03:
			gables.append(top)


static func _is_between(a: Vector3, middle: Vector3, b: Vector3) -> bool:
	var share: float = a.distance_to(middle) / maxf(a.distance_to(b), 0.001)
	return a.lerp(b, minf(share, 1.0)).distance_to(middle) < 0.015


func _height_over(place: Vector2) -> float:
	const MARGIN: float = 0.6
	var height: float = 0.0
	for wing: RoofWing in wings:
		if wing.contains(place, MARGIN):
			height = maxf(height, wing.height_at(place))
	return height
