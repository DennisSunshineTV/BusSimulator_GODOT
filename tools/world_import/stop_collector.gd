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


func _init(extract: OsmExtract, bounds: Rect2, roadside: RoadsideIndex, ground: GroundBuilder) -> void:
	_extract = extract
	_bounds = bounds
	_roadside = roadside
	_ground = ground


func collect(segments: Array[RoadSegment]) -> void:
	var tracer: RouteTracer = RouteTracer.new(_extract, _bounds, segments)
	var known_routes: Dictionary[OsmExtract.Relation, BusRoute] = {}
	# Je Mast die Fahrspuren der Linien, die ihn bedienen: 1 in Richtung der Punkte, 2 dagegen.
	var lanes: Dictionary[int, Dictionary] = {}
	for relation: OsmExtract.Relation in _extract.relations.values():
		if relation.tag("route") != "bus" or not relation.tag("network:metadata").is_empty():
			continue
		var route: BusRoute = _create_route(relation)
		tracer.trace(relation, route)
		known_routes[relation] = route
		for id: int in _stops_of(relation):
			if not lanes.has(id):
				lanes[id] = {}
			for number: int in route.segments.size():
				var segment: RoadSegment = segments[route.segments[number]]
				var known: int = lanes[id].get(segment, 0)
				lanes[id][segment] = known | (1 if route.forwards[number] == 1 else 2)
	var indices: Dictionary[int, int] = {}
	for id: int in _extract.node_tags:
		var tags: Dictionary = _extract.node_tags[id]
		if tags.get("highway", "") == "bus_stop" and _bounds.has_point(_extract.positions[id]):
			var served: Dictionary = lanes.get(id, {})
			indices[id] = _add_stop(id, tags, served)
	for relation: OsmExtract.Relation in known_routes:
		_link_stops(relation, known_routes[relation], indices)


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
		var placer: StopPlacer = StopPlacer.new(_roadside.edges, _roadside.owners)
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
	route.line = relation.tag("ref")
	route.name = relation.tag("name")
	route.origin = relation.tag("from")
	route.destination = relation.tag("to")
	route.via = relation.tag("via")
	_read_service(relation, route)
	return route


func _link_stops(
	relation: OsmExtract.Relation, route: BusRoute, indices: Dictionary[int, int]
) -> void:
	for id: int in _stops_of(relation):
		if indices.has(id) and (route.stops.is_empty() or route.stops[-1] != indices[id]):
			route.stops.append(indices[id])
	if route.stops.is_empty():
		return
	routes.append(route)
	for stop: int in route.stops:
		if route.line not in stops[stop].lines:
			stops[stop].lines.append(route.line)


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
