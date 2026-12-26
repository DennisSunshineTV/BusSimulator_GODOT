class_name JunctionBuilder
extends RefCounted
## Berechnet Kreuzungsflächen mit ausgerundeten Ecken und kürzt die Straßen passend.


const _DIRECTION_LENGTH: float = 10.0
## Zwei Abschnitte, die schärfer als hier abbiegen, erhalten eine ausgerundete Kurve.
const _SHARPEST_BEND: float = deg_to_rad(30.0)
const _CIRCLE_STEPS: int = 40
## Länge der Ausrundung zwischen Straße und Wendeplatz auf beiden Seiten.
const _CIRCLE_FILLET: float = 2.6
const _TURNING_RADIUS: float = 6.5

var junctions: Array[RoadJunction] = []

var _network: RoadNetworkBuilder
var _houses: BuildingCollector
var _turning_nodes: Dictionary[int, bool] = {}
## Beide Enden jedes Abschnitts.
var _arms_of: Dictionary[RoadSegment, Array] = {}
var _edges: EdgeIndex = EdgeIndex.new()


func _init(network: RoadNetworkBuilder, extract: OsmExtract, houses: BuildingCollector) -> void:
	_network = network
	_houses = houses
	for node: int in extract.node_tags:
		if extract.node_tags[node].get("highway", "") in ["turning_circle", "turning_loop"]:
			_turning_nodes[node] = true


func build() -> void:
	var arms_at: Dictionary[int, Array] = {}
	for number: int in _network.segments.size():
		var segment: RoadSegment = _network.segments[number]
		if not segment.is_drivable():
			continue
		segment.start_trim = 0.0
		segment.end_trim = 0.0
		_register(arms_at, segment.start_node, segment, true)
		_register(arms_at, segment.end_node, segment, false)
		for index: int in range(1, segment.points.size()):
			var a: Vector3 = segment.points[index - 1]
			var b: Vector3 = segment.points[index]
			_edges.add(Vector2(a.x, a.z), Vector2(b.x, b.z), number)
	var tangents: Dictionary[int, PackedFloat32Array] = {}
	for node: int in arms_at:
		var arms: Array[JunctionArm] = []
		arms.assign(arms_at[node])
		if arms.size() == 2 and not _is_sharp(arms[0], arms[1]):
			_align(arms[0], arms[1])
		elif arms.size() > 1 and not _is_motorway_merge(arms):
			tangents[node] = _plan_junction(arms_at, node)
		elif (
			arms.size() == 1 and _turning_nodes.has(_network.node_osm_ids[node])
			and _has_room(_network.node_positions[node], arms[0])
		):
			arms[0].trim = sqrt(_circle_radius(arms[0]) ** 2 - arms[0].half_width ** 2) + _CIRCLE_FILLET
	_share_lengths()
	for node: int in arms_at:
		var arms: Array[JunctionArm] = []
		arms.assign(arms_at[node])
		var center: Vector3 = _network.node_positions[node]
		if tangents.has(node):
			_build_junction(center, arms, tangents[node])
		elif arms.size() == 1 and arms[0].trim > 0.0:
			_build_turning_circle(center, arms[0])


## Sortiert die Arme gegen den Uhrzeigersinn und bestimmt, wie weit jeder zurückweicht.
func _plan_junction(arms_at: Dictionary[int, Array], node: int) -> PackedFloat32Array:
	const LEAST_TRIM: float = 0.5
	const WALL_GAP: float = 1.2
	var center: Vector2 = Vector2(_network.node_positions[node].x, _network.node_positions[node].z)
	var is_free: Callable = func(place: Vector2) -> bool:
		return _houses.is_free(center + place, WALL_GAP) and not _houses.covers(center + place)
	var arms: Array[JunctionArm] = []
	arms.assign(arms_at[node])
	arms.sort_custom(
		func(a: JunctionArm, b: JunctionArm) -> bool:
			return atan2(-a.direction.y, a.direction.x) < atan2(-b.direction.y, b.direction.x)
	)
	arms_at[node] = arms
	for arm: JunctionArm in arms:
		arm.trim = LEAST_TRIM
	var tangents: PackedFloat32Array = []
	for index: int in arms.size():
		tangents.append(CornerFitter.fit(arms[index], arms[(index + 1) % arms.size()], is_free))
	return tangents


## Reichen die Kreuzungen an beiden Enden zusammen weiter, als ein Abschnitt lang ist, teilen
## sie ihn sich. Der kleinere Bedarf geht vor.
func _share_lengths() -> void:
	const LEAST_REST: float = 1.0
	for segment: RoadSegment in _arms_of:
		var smaller: JunctionArm = _arms_of[segment][0]
		var larger: JunctionArm = _arms_of[segment][1]
		if smaller.trim > larger.trim:
			smaller = _arms_of[segment][1]
			larger = _arms_of[segment][0]
		var length: float = segment.length()
		var room: float = maxf(length - LEAST_REST, length * 0.8)
		if smaller.trim + larger.trim > room:
			smaller.trim = minf(smaller.trim, room * 0.5)
			larger.trim = room - smaller.trim


func _register(
	arms_at: Dictionary[int, Array], node: int, segment: RoadSegment, at_start: bool
) -> void:
	var arm: JunctionArm = JunctionArm.new()
	arm.segment = segment
	arm.at_start = at_start
	arm.half_width = segment.width_at_end(not at_start) * 0.5
	arm.sidewalk_left = segment.sidewalk_left if at_start else segment.sidewalk_right
	arm.sidewalk_right = segment.sidewalk_right if at_start else segment.sidewalk_left
	arm.direction = _direction(segment.points, at_start)
	var list: Array = arms_at.get(node, [])
	list.append(arm)
	arms_at[node] = list
	if at_start:
		_arms_of[segment] = []
	_arms_of[segment].append(arm)


static func _direction(points: PackedVector3Array, at_start: bool) -> Vector2:
	var count: int = points.size()
	var origin: Vector3 = points[0] if at_start else points[-1]
	var target: Vector3 = origin
	for step: int in range(1, count):
		target = points[step if at_start else count - 1 - step]
		if origin.distance_to(target) >= _DIRECTION_LENGTH:
			break
	return Vector2(target.x - origin.x, target.z - origin.z).normalized()


static func _is_sharp(a: JunctionArm, b: JunctionArm) -> bool:
	return absf(a.direction.angle_to(-b.direction)) > _SHARPEST_BEND


## Zwei Abschnitte ohne Abzweig erhalten am Übergang dieselbe Querrichtung.
static func _align(a: JunctionArm, b: JunctionArm) -> void:
	var through: Vector2 = (b.direction - a.direction).normalized()
	if through.is_zero_approx():
		return
	for arm: JunctionArm in [a, b] as Array[JunctionArm]:
		# "through" zeigt aus a heraus nach b, also gegen die Richtung von Arm a.
		var along: Vector2 = -through if arm == a else through
		if arm.at_start:
			arm.segment.start_tangent = along
		else:
			arm.segment.end_tangent = -along


## Auffahrten verflechten sich spitzwinklig und werden überlappend gezeichnet.
static func _is_motorway_merge(arms: Array[JunctionArm]) -> bool:
	return arms.any(
		func(arm: JunctionArm) -> bool: return arm.segment.road_class == WorldTypes.RoadClass.MOTORWAY
	)


func _build_junction(center: Vector3, arms: Array[JunctionArm], tangents: PackedFloat32Array) -> void:
	for arm: JunctionArm in arms:
		arm.set_trim()

	var junction: RoadJunction = RoadJunction.new()
	junction.center = center
	junction.surface = arms[0].segment.surface
	var best: float = INF
	for arm: JunctionArm in arms:
		if arm.segment.rank() < best:
			best = arm.segment.rank()
			junction.surface = arm.segment.surface
		junction.in_town = junction.in_town or arm.segment.in_town
	for index: int in arms.size():
		var arm: JunctionArm = arms[index]
		var next: JunctionArm = arms[(index + 1) % arms.size()]
		var corner: PackedVector3Array = CornerFitter.curve(arm, next, tangents[index])
		junction.outline.append(arm.edge_right)
		junction.outline.append_array(corner.slice(0, corner.size() - 1))
		junction.corners.append(corner)
		junction.corner_sidewalks.append(CornerFitter.walks_around(corner, arm, next))
		if arms.size() > 2:
			_mark_priority(arm, best)
	_repair_outline(junction, arms)
	junctions.append(junction)


## Dicht beieinander liegende Abzweige lassen keinen Platz für Ausrundungen und
## ergeben sich überschneidende Umrisse. Dann gilt die konvexe Hülle der Einmündungen.
static func _repair_outline(junction: RoadJunction, arms: Array[JunctionArm]) -> void:
	var flat: PackedVector2Array = []
	var heights: Dictionary[Vector2, float] = {}
	for point: Vector3 in junction.outline:
		flat.append(Vector2(point.x, point.z))
	if not Polygons.triangulate(flat).is_empty():
		return
	flat.clear()
	for arm: JunctionArm in arms:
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
	junction: RoadJunction, arms: Array[JunctionArm], from: Vector3, to: Vector3
) -> void:
	var sidewalks: Vector2 = Vector2.ZERO
	for arm: JunctionArm in arms:
		if from.is_equal_approx(arm.edge_right) and to.is_equal_approx(arm.edge_left):
			return
		if from.is_equal_approx(arm.edge_left):
			sidewalks.x = arm.sidewalk_left
		if to.is_equal_approx(arm.edge_right):
			sidewalks.y = arm.sidewalk_right
	junction.corners.append(PackedVector3Array([from, to]))
	junction.corner_sidewalks.append(sidewalks)


## Wer auf eine wichtigere Straße trifft, muss warten. Aus Einbahnstraßen, die hier beginnen, kommt
## niemand.
static func _mark_priority(arm: JunctionArm, best: float) -> void:
	var yields: bool = (
		best <= WorldTypes.RoadClass.MINOR
		and arm.segment.rank() > best
		and arm.segment.road_class <= WorldTypes.RoadClass.LIVING
		and not (arm.at_start and arm.segment.oneway)
	)
	if arm.at_start:
		arm.segment.yields_at_start = yields
	else:
		arm.segment.yields_at_end = yields


## Ob ein Wendeplatz neben die übrigen Straßen passt.
func _has_room(center: Vector3, arm: JunctionArm) -> bool:
	const FARTHEST: float = 16.0
	var middle: Vector2 = Vector2(center.x, center.z)
	for edge: int in _edges.near(middle, FARTHEST):
		var other: RoadSegment = _network.segments[_edges.owners[edge]]
		if other == arm.segment:
			continue
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
			middle, _edges.starts[edge], _edges.ends[edge]
		)
		if closest.distance_to(middle) < _circle_radius(arm) + other.widest() * 0.5 + 1.0:
			return false
	return true


static func _circle_radius(arm: JunctionArm) -> float:
	return maxf(_TURNING_RADIUS, arm.half_width + 1.5)


func _build_turning_circle(center: Vector3, arm: JunctionArm) -> void:
	var radius: float = _circle_radius(arm)
	arm.set_trim()
	var junction: RoadJunction = RoadJunction.new()
	junction.center = center
	junction.surface = arm.segment.surface
	junction.in_town = arm.segment.in_town
	var middle: Vector2 = Vector2(center.x, center.z)
	var start: Vector2 = Vector2(arm.edge_left.x, arm.edge_left.z) - middle
	var end: Vector2 = Vector2(arm.edge_right.x, arm.edge_right.z) - middle
	# Von der linken Kante gegen den Uhrzeigersinn (von oben) um den Platz herum.
	var turn: float = _CIRCLE_FILLET / radius
	var first: Vector2 = start.normalized().rotated(-turn) * radius
	var last: Vector2 = end.normalized().rotated(turn) * radius
	var sweep: float = -fposmod(first.angle() - last.angle(), TAU)
	var flat: PackedVector2Array = CornerFitter.fillet(start, arm.outward, first)
	for step: int in range(1, _CIRCLE_STEPS):
		flat.append(first.rotated(sweep * step / float(_CIRCLE_STEPS)))
	var back: PackedVector2Array = CornerFitter.fillet(end, arm.outward, last)
	back.reverse()
	flat.append_array(back)
	CornerFitter.drop_reversals(flat)
	var corner: PackedVector3Array = []
	for index: int in flat.size():
		var from_end: int = mini(index, flat.size() - 1 - index)
		var edge: Vector3 = arm.edge_left if index * 2 < flat.size() else arm.edge_right
		var height: float = lerpf(edge.y, center.y, minf(from_end / float(CornerFitter.FILLET_STEPS), 1.0))
		corner.append(Vector3(middle.x + flat[index].x, height, middle.y + flat[index].y))
	corner[0] = arm.edge_left
	corner[-1] = arm.edge_right
	junction.outline.append(arm.edge_right)
	junction.outline.append_array(corner.slice(0, corner.size() - 1))
	junction.corners.append(corner)
	junction.corner_sidewalks.append(Vector2(arm.sidewalk_left, arm.sidewalk_right))
	junctions.append(junction)
