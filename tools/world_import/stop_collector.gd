class_name StopCollector
extends RefCounted
## Liest Haltestellen und Linienwege aus OSM und stellt die Masten an die richtige Straßenseite.

const _SAME_STOP_DISTANCE: float = 9.0

var stops: Array[BusStop] = []
var routes: Array[BusRoute] = []

var _extract: OsmExtract
var _bounds: Rect2
var _roadside: RoadsideIndex
var _ground: GroundBuilder
var _houses: BuildingCollector


func _init(
	extract: OsmExtract, bounds: Rect2, roadside: RoadsideIndex, ground: GroundBuilder, houses: BuildingCollector
) -> void:
	_houses = houses
	_extract = extract
	_bounds = bounds
	_roadside = roadside
	_ground = ground


## Linien enden vor den Abschnitten in [param closed], auf denen eine Sperre steht.
func collect(segments: Array[RoadSegment], closed: Dictionary[RoadSegment, bool]) -> void:
	var tracer: RouteTracer = RouteTracer.new(_extract, _bounds, segments)
	var known_routes: Dictionary[OsmExtract.Relation, BusRoute] = {}
	# Je Mast die Fahrspuren der Linien, die ihn bedienen, siehe [method StopPlacer.find_on_lanes].
	var lanes: Dictionary[int, Dictionary] = {}
	for relation: OsmExtract.Relation in _extract.relations.values():
		if relation.tag("route") != "bus" or not relation.tag("network:metadata").is_empty():
			continue
		var route: BusRoute = _create_route(relation)
		tracer.trace(relation, route)
		tracer.keep_longest_run(route, closed)
		known_routes[relation] = route
		for id: int in _stops_of(relation):
			if not lanes.has(id):
				lanes[id] = {}
			_add_lanes(route, segments, lanes[id])
	var indices: Dictionary[int, int] = {}
	for id: int in _extract.node_tags:
		var tags: Dictionary = _extract.node_tags[id]
		if tags.get("highway", "") == "bus_stop" and _bounds.has_point(_extract.positions[id]):
			var served: Dictionary = lanes.get(id, {})
			indices[id] = _add_stop(id, tags, served)
	for relation: OsmExtract.Relation in known_routes:
		_link_stops(relation, known_routes[relation], indices, tracer, segments)


## Trägt die Fahrspuren einer Linie ein, siehe [method StopPlacer.find_on_lanes].
static func _add_lanes(route: BusRoute, segments: Array[RoadSegment], lanes: Dictionary) -> void:
	var passed: Dictionary[RoadSegment, bool] = {}
	for number: int in route.segments.size():
		var segment: RoadSegment = segments[route.segments[number]]
		var known: int = lanes.get(segment, 0)
		if not passed.has(segment):
			known += StopPlacer.LINE
			passed[segment] = true
		lanes[segment] = known | (1 if route.forwards[number] == 1 else 2)


static func _stops_of(relation: OsmExtract.Relation) -> PackedInt64Array:
	var result: PackedInt64Array = []
	for member: Array in relation.members:
		if member[0] == "node":
			var id: int = member[1]
			result.append(id)
	return result


## Liefert die Nummer der Haltestelle; Masten dicht beieinander werden eine.
func _add_stop(id: int, tags: Dictionary, lanes: Dictionary) -> int:
	var position: Vector2 = _extract.positions[id]
	var stop: BusStop = BusStop.new()
	stop.osm_id = id
	stop.name = tags.get("name", "")
	# Etwa „Plaidter Straße, Ochtendung“.
	var full_name: String = tags.get("ref_name", "")
	stop.village = full_name.get_slice(", ", 1) if ", " in full_name else ""
	stop.shelter = tags.get("shelter", "") == "yes"
	stop.bench = tags.get("bench", "") == "yes" or stop.shelter
	var road: RoadsideIndex.Place = _roadside.nearest(position)
	if road != null:
		var right: Vector2 = Vector2(-road.direction.y, road.direction.x)
		var side: float = 1.0 if (position - road.center).dot(right) >= 0.0 else -1.0
		var walk: float = road.segment.sidewalk_right if side > 0.0 else road.segment.sidewalk_left
		stop.facing = -right * side
		position = road.center - stop.facing * RoadsideIndex.half_at(road.segment, road.center)
		var placer: StopPlacer = StopPlacer.new(_roadside.edges, _roadside.owners, _houses)
		var spot: StopPlacer.Spot = placer.find_on_lanes(_extract.positions[id], lanes)
		if spot == null:
			spot = placer.find(position, stop.facing)
		if spot != null:
			position = spot.position
			stop.facing = spot.facing
			walk = spot.segment.sidewalk_right if spot.side > 0.0 else spot.segment.sidewalk_left
		position -= stop.facing * minf(0.6, maxf(walk - 0.3, 0.6))
	for index: int in stops.size():
		var other: BusStop = stops[index]
		var there: Vector2 = Vector2(other.position.x, other.position.z)
		if there.distance_to(position) < _SAME_STOP_DISTANCE and other.facing.dot(stop.facing) > 0.5:
			if other.name.is_empty():
				other.name = stop.name
			if other.village.is_empty():
				other.village = stop.village
			return index
	stop.position = Vector3(position.x, _ground.height_at(position), position.y)
	stops.append(stop)
	return stops.size() - 1


static func _create_route(relation: OsmExtract.Relation) -> BusRoute:
	var route: BusRoute = BusRoute.new()
	# Bei „4/14“ fährt der Bus unter beiden Nummern; der Rückweg trägt nur die letzte.
	var number: String = relation.tag("ref")
	route.line = number.get_slice("/", number.get_slice_count("/") - 1)
	route.name = relation.tag("name")
	route.origin = relation.tag("from")
	route.destination = relation.tag("to")
	route.via = relation.tag("via")
	_read_service(relation, route)
	return route


## Manche Haltestelle ist in OSM nur ein Mast für beide Richtungen; der Gegenrichtung fehlt dann
## einer auf ihrer Straßenseite.
func _link_stops(
	relation: OsmExtract.Relation, route: BusRoute, indices: Dictionary[int, int], tracer: RouteTracer,
	segments: Array[RoadSegment]
) -> void:
	var own_lanes: Dictionary = {}
	_add_lanes(route, segments, own_lanes)
	for id: int in _stops_of(relation):
		if not indices.has(id):
			continue
		var number: int = indices[id]
		var place: Vector3 = stops[number].position
		if not tracer.passes(route, Vector2(place.x, place.z)):
			continue
		if not _is_at_right(route, segments, stops[number]):
			number = _add_stop(id, _extract.node_tags[id], own_lanes)
		if route.stops.is_empty() or route.stops[-1] != number:
			route.stops.append(number)
	if route.stops.is_empty():
		return
	routes.append(route)
	for stop: int in route.stops:
		if route.line not in stops[stop].lines:
			stops[stop].lines.append(route.line)


## Ob die Linie so an der Haltestelle vorbeifährt, dass sie rechts liegt.
static func _is_at_right(route: BusRoute, segments: Array[RoadSegment], stop: BusStop) -> bool:
	const REACH: float = 8.0
	const SAME_WAY: float = 0.6
	var place: Vector2 = Vector2(stop.position.x, stop.position.z)
	var travel: Vector2 = Vector2(-stop.facing.y, stop.facing.x)
	for number: int in route.segments.size():
		var points: PackedVector3Array = segments[route.segments[number]].points
		var way: float = 1.0 if route.forwards[number] == 1 else -1.0
		for index: int in range(1, points.size()):
			var a: Vector2 = Vector2(points[index - 1].x, points[index - 1].z)
			var b: Vector2 = Vector2(points[index].x, points[index].z)
			if Geometry2D.get_closest_point_to_segment(place, a, b).distance_to(place) > REACH:
				continue
			if (b - a).normalized().dot(travel) * way > SAME_WAY:
				return true
	return false


## Takt „01:00“ und Betriebszeit „Mo-Fr 06:00-17:00; …“ aus den Merkmalen der Linie.
static func _read_service(relation: OsmExtract.Relation, route: BusRoute) -> void:
	var interval: PackedStringArray = relation.tag("interval").split(":")
	if interval.size() == 2:
		route.interval = interval[0].to_int() * 60 + interval[1].to_int()
	var hours: RegExMatch = RegEx.create_from_string(
		"^\\S+ (\\d+):\\d+-(\\d+):\\d+"
	).search(relation.tag("opening_hours"))
	if hours != null:
		route.first_hour = hours.get_string(1).to_int()
		route.last_hour = hours.get_string(2).to_int()
