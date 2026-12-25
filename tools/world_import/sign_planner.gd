class_name SignPlanner
extends RefCounted
## Leitet Verkehrs- und Straßennamensschilder aus dem fertigen Straßennetz ab.
##
## Blickrichtung aller Schilder: dem betroffenen Verkehr entgegen.


## Anschluss eines Abschnitts an einem Netzknoten.
class Arm:
	extends RefCounted
	var segment: RoadSegment
	var at_start: bool

	## Vom Knoten weg in den Abschnitt hinein.
	func outward() -> Vector2:
		var points: PackedVector3Array = segment.points
		var count: int = points.size()
		var from: Vector3 = points[0] if at_start else points[-1]
		var to: Vector3 = points[1] if at_start else points[count - 2]
		return Vector2(to.x - from.x, to.z - from.z).normalized()

	func is_yielding() -> bool:
		return segment.yields_at_start if at_start else segment.yields_at_end

	## Ob Verkehr vom Knoten aus in diesen Abschnitt fahren darf.
	func can_enter() -> bool:
		return at_start or not segment.oneway


const _TOWN_SIGN_SPACING: float = 260.0
const _VILLAGE_REACH: float = 2600.0
const _RURAL_LIMIT: int = 100

var _points: PointBuilder
var _arms: Dictionary[int, Array] = {}
var _villages: Dictionary[String, Vector2] = {}


func _init(points: PointBuilder, extract: OsmExtract) -> void:
	_points = points
	for id: int in extract.node_tags:
		var tags: Dictionary = extract.node_tags[id]
		if tags.get("place", "") in ["village", "town"]:
			var village: String = tags.get("name", "")
			_villages[village] = extract.positions[id]


func plan(segments: Array[RoadSegment], junctions: Array[RoadJunction]) -> void:
	for segment: RoadSegment in segments:
		if segment.is_drivable() and segment.road_class != WorldTypes.RoadClass.MOTORWAY:
			_register(segment.start_node, segment, true)
			_register(segment.end_node, segment, false)
	for node: int in _arms:
		var arms: Array[Arm] = []
		arms.assign(_arms[node])
		_plan_priority(arms)
		if arms.size() == 2:
			_plan_transition(arms[0], arms[1])
			_plan_transition(arms[1], arms[0])
	_plan_street_names(junctions)


func _register(node: int, segment: RoadSegment, at_start: bool) -> void:
	var arm: Arm = Arm.new()
	arm.segment = segment
	arm.at_start = at_start
	var list: Array = _arms.get(node, [])
	list.append(arm)
	_arms[node] = list


static func _is_through_road(segment: RoadSegment) -> bool:
	return segment.road_class in [WorldTypes.RoadClass.MAIN, WorldTypes.RoadClass.MINOR]


func _plan_priority(arms: Array[Arm]) -> void:
	if not arms.any(func(arm: Arm) -> bool: return arm.is_yielding()):
		return
	for arm: Arm in arms:
		var arrives: bool = not arm.at_start or not arm.segment.oneway
		if _is_through_road(arm.segment) and not arm.is_yielding() and arrives:
			_points.add_junction_sign(arm.segment, arm.at_start, WorldTypes.PointKind.PRIORITY, 7.0)


## Übergang für Verkehr, der aus [param from] nach [param to] fährt.
func _plan_transition(from: Arm, to: Arm) -> void:
	if not to.can_enter() or to.segment.bridge or from.segment.bridge:
		return
	var heading: Vector2 = to.outward()
	var start: Vector3 = to.segment.points[0] if to.at_start else to.segment.points[-1]
	var at: Vector2 = Vector2(start.x, start.z)
	var beside: Vector2 = Vector2(-heading.y, heading.x) * (to.segment.width_at_end(not to.at_start) * 0.5 + 1.5)
	if from.segment.in_town != to.segment.in_town:
		if to.segment.in_town and to.segment.road_class <= WorldTypes.RoadClass.LOCAL:
			_add_town_sign(at, beside, heading)
		return
	if not _is_through_road(to.segment) or not _is_through_road(from.segment):
		return
	var old_limit: int = from.segment.speed_limit
	var new_limit: int = to.segment.speed_limit
	if old_limit == new_limit:
		return
	if new_limit < _RURAL_LIMIT:
		_points.add_point(WorldTypes.PointKind.SPEED_LIMIT, at + beside, -heading, str(new_limit))
	elif old_limit < _RURAL_LIMIT:
		_points.add_point(WorldTypes.PointKind.SPEED_END, at + beside, -heading, str(old_limit))


func _add_town_sign(at: Vector2, beside: Vector2, heading: Vector2) -> void:
	var village: String = ""
	var best: float = _VILLAGE_REACH
	for candidate: String in _villages:
		var distance: float = _villages[candidate].distance_to(at)
		if distance < best:
			best = distance
			village = candidate
	# Übergänge innerhalb des Orts oder ortsauswärts sind keine Ortseinfahrten.
	if village.is_empty() or (_villages[village] - at).normalized().dot(heading) < 0.2:
		return
	for point: WorldPoint in _points.points:
		if (
			point.kind == WorldTypes.PointKind.CITY_LIMIT
			and Vector2(point.position.x, point.position.z).distance_to(at) < _TOWN_SIGN_SPACING
		):
			return
	_points.add_point(WorldTypes.PointKind.CITY_LIMIT, at + beside, -heading, village)


## Ein Mast je Kreuzung mit den Namen zweier verschiedener Straßen.
func _plan_street_names(junctions: Array[RoadJunction]) -> void:
	var at_center: Dictionary[Vector3i, Array] = {}
	for list: Array in _arms.values():
		var first: Arm = list[0]
		var place: Vector3 = first.segment.points[0] if first.at_start else first.segment.points[-1]
		at_center[Vector3i(place.round())] = list
	for junction: RoadJunction in junctions:
		if not junction.in_town:
			continue
		var arms: Array = at_center.get(Vector3i(junction.center.round()), [])
		var names: Dictionary[String, Vector2] = {}
		for arm: Arm in arms:
			if not arm.segment.name.is_empty() and not names.has(arm.segment.name):
				names[arm.segment.name] = arm.outward()
		if names.size() < 2:
			continue
		var spot: Vector2 = _corner_spot(junction)
		if spot == Vector2.INF:
			continue
		for street: String in names.keys().slice(0, 2):
			_points.add_point(WorldTypes.PointKind.STREET_NAME, spot, names[street], street)


## Platz an einer Ecke, möglichst so weit vom Bordstein, dass abbiegende Busse darüber hinwegschwenken
## können.
func _corner_spot(junction: RoadJunction) -> Vector2:
	const USUAL_GAP: float = 1.1
	const LEAST_GAP: float = 0.35
	var center: Vector2 = Vector2(junction.center.x, junction.center.z)
	for gap: float in [USUAL_GAP, LEAST_GAP] as Array[float]:
		for index: int in junction.corners.size():
			var corner: PackedVector3Array = junction.corners[index]
			if corner.size() < 4:
				continue
			var middle: Vector3 = corner[floori(corner.size() * 0.5)]
			var flat: Vector2 = Vector2(middle.x, middle.z)
			var walk: Vector2 = junction.corner_sidewalks[index]
			var beside: float = maxf(maxf(walk.x, walk.y) + LEAST_GAP, gap)
			var spot: Vector2 = flat + (flat - center).normalized() * beside
			if _points.houses.is_free(spot, 0.4):
				return spot
	return Vector2.INF
