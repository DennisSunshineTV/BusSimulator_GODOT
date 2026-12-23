class_name JunctionBuilder
extends RefCounted
## Berechnet Kreuzungsflächen mit ausgerundeten Ecken und kürzt die Straßen passend.


class Arm:
	extends RefCounted
	var segment: RoadSegment
	var at_start: bool
	var direction: Vector2
	var half_width: float
	var trim: float = 0.5
	## Gehwege von der Kreuzung aus gesehen.
	var sidewalk_left: float
	var sidewalk_right: float
	var edge_left: Vector3
	var edge_right: Vector3
	var outward: Vector2

	func set_trim() -> void:
		var length: float = segment.length()
		trim = minf(trim, length * 0.45)
		if at_start:
			segment.start_trim = trim
		else:
			segment.end_trim = trim
		var points: PackedVector3Array = segment.points
		var travelled: float = 0.0
		var count: int = points.size()
		for step: int in range(1, count):
			var a: Vector3 = points[step - 1 if at_start else count - step]
			var b: Vector3 = points[step if at_start else count - step - 1]
			var part: float = a.distance_to(b)
			if travelled + part >= trim or step == count - 1:
				var at: Vector3 = a.lerp(b, clampf((trim - travelled) / maxf(part, 0.001), 0.0, 1.0))
				outward = Vector2(b.x - a.x, b.z - a.z).normalized()
				var left: Vector2 = JunctionBuilder._left_of(outward) * half_width
				edge_left = at + Vector3(left.x, 0.0, left.y)
				edge_right = at - Vector3(left.x, 0.0, left.y)
				return
			travelled += part


const _DIRECTION_LENGTH: float = 10.0
const _MAX_TANGENT: float = 12.0
const _MAX_TRIM: float = 32.0
const _CURVE_STEPS: int = 7
const _TURNING_RADIUS: float = 6.5
## Fast gestreckte Winkel bilden keine Ecke.
const _STRAIGHT_ANGLE: float = deg_to_rad(165.0)

var junctions: Array[RoadJunction] = []

var _network: RoadNetworkBuilder
var _turning_nodes: Dictionary[int, bool] = {}


func _init(network: RoadNetworkBuilder, extract: OsmExtract) -> void:
	_network = network
	for node: int in extract.node_tags:
		if extract.node_tags[node].get("highway", "") in ["turning_circle", "turning_loop"]:
			_turning_nodes[node] = true


func build() -> void:
	var arms_at: Dictionary[int, Array] = {}
	for segment: RoadSegment in _network.segments:
		if segment.is_drivable():
			_register(arms_at, segment.start_node, segment, true)
			_register(arms_at, segment.end_node, segment, false)
	for node: int in arms_at:
		var arms: Array[Arm] = []
		arms.assign(arms_at[node])
		var center: Vector3 = _network.node_positions[node]
		if arms.size() == 2:
			_align(arms[0], arms[1])
		elif arms.size() > 2 and not _is_motorway_merge(arms):
			_build_junction(center, arms)
		elif arms.size() == 1 and _turning_nodes.has(_network.node_osm_ids[node]):
			_build_turning_circle(center, arms[0])


static func _left_of(direction: Vector2) -> Vector2:
	return Vector2(direction.y, -direction.x)


func _register(
	arms_at: Dictionary[int, Array], node: int, segment: RoadSegment, at_start: bool
) -> void:
	var arm: Arm = Arm.new()
	arm.segment = segment
	arm.at_start = at_start
	arm.half_width = segment.width * 0.5
	arm.sidewalk_left = segment.sidewalk_left if at_start else segment.sidewalk_right
	arm.sidewalk_right = segment.sidewalk_right if at_start else segment.sidewalk_left
	arm.direction = _direction(segment.points, at_start)
	var list: Array = arms_at.get(node, [])
	list.append(arm)
	arms_at[node] = list


static func _direction(points: PackedVector3Array, at_start: bool) -> Vector2:
	var count: int = points.size()
	var origin: Vector3 = points[0] if at_start else points[-1]
	var target: Vector3 = origin
	for step: int in range(1, count):
		target = points[step if at_start else count - 1 - step]
		if origin.distance_to(target) >= _DIRECTION_LENGTH:
			break
	return Vector2(target.x - origin.x, target.z - origin.z).normalized()


## Zwei Abschnitte ohne Abzweig erhalten am Übergang dieselbe Querrichtung.
static func _align(a: Arm, b: Arm) -> void:
	var through: Vector2 = (b.direction - a.direction).normalized()
	if through.is_zero_approx():
		return
	for arm: Arm in [a, b] as Array[Arm]:
		# "through" zeigt aus a heraus nach b, also gegen die Richtung von Arm a.
		var along: Vector2 = -through if arm == a else through
		if arm.at_start:
			arm.segment.start_tangent = along
		else:
			arm.segment.end_tangent = -along


## Auffahrten verflechten sich spitzwinklig und werden überlappend gezeichnet.
static func _is_motorway_merge(arms: Array[Arm]) -> bool:
	return arms.any(
		func(arm: Arm) -> bool: return arm.segment.road_class == WorldTypes.RoadClass.MOTORWAY
	)


func _build_junction(center: Vector3, arms: Array[Arm]) -> void:
	arms.sort_custom(
		func(a: Arm, b: Arm) -> bool:
			return atan2(-a.direction.y, a.direction.x) < atan2(-b.direction.y, b.direction.x)
	)
	var tangents: PackedFloat32Array = []
	for index: int in arms.size():
		tangents.append(_fit_corner(arms[index], arms[(index + 1) % arms.size()]))
	for arm: Arm in arms:
		arm.set_trim()

	var junction: RoadJunction = RoadJunction.new()
	junction.center = center
	junction.surface = arms[0].segment.surface
	var best: WorldTypes.RoadClass = WorldTypes.RoadClass.STEPS
	for arm: Arm in arms:
		if arm.segment.road_class < best:
			best = arm.segment.road_class
			junction.surface = arm.segment.surface
		junction.in_town = junction.in_town or arm.segment.in_town
	for index: int in arms.size():
		var arm: Arm = arms[index]
		var next: Arm = arms[(index + 1) % arms.size()]
		var corner: PackedVector3Array = _corner_line(arm, next, tangents[index])
		junction.outline.append(arm.edge_right)
		junction.outline.append_array(corner.slice(0, corner.size() - 1))
		junction.corners.append(corner)
		junction.corner_sidewalks.append(Vector2(arm.sidewalk_left, next.sidewalk_right))
		_mark_priority(arm, best)
	_repair_outline(junction, arms)
	junctions.append(junction)


## Dicht beieinander liegende Abzweige lassen keinen Platz für Ausrundungen und
## ergeben sich überschneidende Umrisse. Dann gilt die konvexe Hülle der Einmündungen.
static func _repair_outline(junction: RoadJunction, arms: Array[Arm]) -> void:
	var flat: PackedVector2Array = []
	var heights: Dictionary[Vector2, float] = {}
	for point: Vector3 in junction.outline:
		flat.append(Vector2(point.x, point.z))
	if not Geometry2D.triangulate_polygon(flat).is_empty():
		return
	flat.clear()
	for arm: Arm in arms:
		for edge: Vector3 in [arm.edge_left, arm.edge_right] as Array[Vector3]:
			var corner: Vector2 = Vector2(edge.x, edge.z)
			flat.append(corner)
			heights[corner] = edge.y
	var hull: PackedVector2Array = Geometry2D.convex_hull(flat)
	if hull.size() > 1 and hull[0] == hull[-1]:
		hull.remove_at(hull.size() - 1)
	var area: float = 0.0
	for index: int in hull.size():
		area += hull[index - 1].cross(hull[index])
	if area > 0.0:
		hull.reverse()
	junction.outline.clear()
	junction.corners.clear()
	junction.corner_sidewalks.clear()
	for point: Vector2 in hull:
		junction.outline.append(Vector3(point.x, heights[point], point.y))
	for index: int in junction.outline.size():
		_add_hull_corner(junction, arms, junction.outline[index - 1], junction.outline[index])


## Bordstein entlang einer Hüllkante, sofern dort keine Straße einmündet.
static func _add_hull_corner(
	junction: RoadJunction, arms: Array[Arm], from: Vector3, to: Vector3
) -> void:
	var sidewalks: Vector2 = Vector2.ZERO
	for arm: Arm in arms:
		if from.is_equal_approx(arm.edge_right) and to.is_equal_approx(arm.edge_left):
			return
		if from.is_equal_approx(arm.edge_left):
			sidewalks.x = arm.sidewalk_left
		if to.is_equal_approx(arm.edge_right):
			sidewalks.y = arm.sidewalk_right
	junction.corners.append(PackedVector3Array([from, to]))
	junction.corner_sidewalks.append(sidewalks)


static func _mark_priority(arm: Arm, best: WorldTypes.RoadClass) -> void:
	var road_class: WorldTypes.RoadClass = arm.segment.road_class
	var yields: bool = (
		best <= WorldTypes.RoadClass.MINOR
		and road_class > best
		and road_class <= WorldTypes.RoadClass.LIVING
	)
	if arm.at_start:
		arm.segment.yields_at_start = yields
	else:
		arm.segment.yields_at_end = yields


## Kürzt beide Arme bis hinter die Ausrundung zwischen linker Kante von
## [param arm] und rechter Kante von [param next]; liefert die Tangentenlänge.
static func _fit_corner(arm: Arm, next: Arm) -> float:
	var angle: float = fposmod(
		atan2(-next.direction.y, next.direction.x) - atan2(-arm.direction.y, arm.direction.x), TAU
	)
	if angle > _STRAIGHT_ANGLE:
		return 0.0
	var from: Vector2 = _left_of(arm.direction) * arm.half_width
	var to: Vector2 = -_left_of(next.direction) * next.half_width
	var hit: Variant = Geometry2D.line_intersects_line(from, arm.direction, to, next.direction)
	if hit == null:
		return 0.0
	var corner: Vector2 = hit
	var radius: float = minf(_corner_radius(arm.segment), _corner_radius(next.segment))
	var tangent: float = minf(radius / tan(angle * 0.5), _MAX_TANGENT)
	arm.trim = clampf((corner - from).dot(arm.direction) + tangent, arm.trim, _MAX_TRIM)
	next.trim = clampf((corner - to).dot(next.direction) + tangent, next.trim, _MAX_TRIM)
	return tangent


static func _corner_radius(segment: RoadSegment) -> float:
	match segment.road_class:
		WorldTypes.RoadClass.LINK, WorldTypes.RoadClass.MAIN, WorldTypes.RoadClass.MINOR:
			return 8.0 if segment.in_town else 12.0
		WorldTypes.RoadClass.LOCAL:
			return 5.0
	return 2.5


static func _corner_line(arm: Arm, next: Arm, tangent: float) -> PackedVector3Array:
	var from: Vector2 = Vector2(arm.edge_left.x, arm.edge_left.z)
	var to: Vector2 = Vector2(next.edge_right.x, next.edge_right.z)
	var flat: PackedVector2Array = [from]
	var hit: Variant = Geometry2D.line_intersects_line(from, arm.outward, to, next.outward)
	if tangent > 0.0 and hit != null:
		var control: Vector2 = hit
		var reach_from: float = (from - control).dot(arm.outward)
		var reach_to: float = (to - control).dot(next.outward)
		if reach_from >= 0.0 and reach_to >= 0.0:
			var a: Vector2 = control + arm.outward * minf(reach_from, tangent)
			var b: Vector2 = control + next.outward * minf(reach_to, tangent)
			for step: int in _CURVE_STEPS + 1:
				var t: float = step / float(_CURVE_STEPS)
				flat.append(a.lerp(control, t).lerp(control.lerp(b, t), t))
	flat.append(to)

	var total: float = 0.0
	for index: int in range(1, flat.size()):
		total += flat[index - 1].distance_to(flat[index])
	var line: PackedVector3Array = []
	var travelled: float = 0.0
	for index: int in flat.size():
		if index > 0:
			var part: float = flat[index - 1].distance_to(flat[index])
			travelled += part
			if part < 0.02 and index < flat.size() - 1:
				continue
		var height: float = lerpf(
			arm.edge_left.y, next.edge_right.y, travelled / maxf(total, 0.001)
		)
		line.append(Vector3(flat[index].x, height, flat[index].y))
	return line


func _build_turning_circle(center: Vector3, arm: Arm) -> void:
	var radius: float = maxf(_TURNING_RADIUS, arm.half_width + 1.5)
	arm.trim = sqrt(radius * radius - arm.half_width * arm.half_width)
	arm.set_trim()
	var junction: RoadJunction = RoadJunction.new()
	junction.center = center
	junction.surface = arm.segment.surface
	junction.in_town = arm.segment.in_town
	var middle: Vector2 = Vector2(center.x, center.z)
	var start: Vector2 = Vector2(arm.edge_left.x, arm.edge_left.z) - middle
	var end: Vector2 = Vector2(arm.edge_right.x, arm.edge_right.z) - middle
	# Von der linken Kante gegen den Uhrzeigersinn (von oben) um den Platz herum.
	var sweep: float = -fposmod(start.angle() - end.angle(), TAU)
	var corner: PackedVector3Array = [arm.edge_left]
	for step: int in range(1, 24):
		var share: float = step / 24.0
		var offset: Vector2 = start.normalized().rotated(sweep * share) * radius
		corner.append(Vector3(middle.x + offset.x, center.y, middle.y + offset.y))
	corner.append(arm.edge_right)
	junction.outline.append(arm.edge_right)
	junction.outline.append_array(corner.slice(0, corner.size() - 1))
	junction.corners.append(corner)
	junction.corner_sidewalks.append(Vector2(arm.sidewalk_left, arm.sidewalk_right))
	junctions.append(junction)
