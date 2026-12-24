class_name ObjectBuilder
extends RefCounted
## Gebäude, Haltestellen, Einzelobjekte und Linienobjekte aus OSM.

const _KINDS: Dictionary[String, WorldTypes.BuildingKind] = {
	"house": WorldTypes.BuildingKind.HOUSE,
	"detached": WorldTypes.BuildingKind.HOUSE,
	"semidetached_house": WorldTypes.BuildingKind.HOUSE,
	"terrace": WorldTypes.BuildingKind.HOUSE,
	"residential": WorldTypes.BuildingKind.HOUSE,
	"apartments": WorldTypes.BuildingKind.APARTMENTS,
	"garage": WorldTypes.BuildingKind.GARAGE,
	"garages": WorldTypes.BuildingKind.GARAGE,
	"carport": WorldTypes.BuildingKind.CANOPY,
	"roof": WorldTypes.BuildingKind.CANOPY,
	"barn": WorldTypes.BuildingKind.FARM,
	"farm": WorldTypes.BuildingKind.FARM,
	"farm_auxiliary": WorldTypes.BuildingKind.FARM,
	"stable": WorldTypes.BuildingKind.FARM,
	"industrial": WorldTypes.BuildingKind.INDUSTRIAL,
	"warehouse": WorldTypes.BuildingKind.INDUSTRIAL,
	"commercial": WorldTypes.BuildingKind.INDUSTRIAL,
	"retail": WorldTypes.BuildingKind.INDUSTRIAL,
	"hangar": WorldTypes.BuildingKind.INDUSTRIAL,
	"church": WorldTypes.BuildingKind.CHURCH,
	"chapel": WorldTypes.BuildingKind.CHURCH,
	"school": WorldTypes.BuildingKind.PUBLIC,
	"kindergarten": WorldTypes.BuildingKind.PUBLIC,
	"hospital": WorldTypes.BuildingKind.PUBLIC,
	"public": WorldTypes.BuildingKind.PUBLIC,
	"civic": WorldTypes.BuildingKind.PUBLIC,
	"shed": WorldTypes.BuildingKind.SHED,
	"hut": WorldTypes.BuildingKind.SHED,
	"greenhouse": WorldTypes.BuildingKind.SHED,
}
const _TREE_ROW_SPACING: float = 9.0
const _LAMP_SPACING: float = 34.0
const _SAME_STOP_DISTANCE: float = 9.0
const _TOWN_BUILDING_DISTANCE: float = 24.0
const _ROADSIDE_GAP: float = 0.4
const _CORNER_GAP: float = 0.75
const _LAMP_CORNER_GAP: float = 1.1
## So weit vor der Kreuzung darf das Stoppschild in OSM eingetragen sein.
const _STOP_NODE_REACH: float = 25.0
## Objekte, die weder auf der Fahrbahn noch in Gebäuden stehen dürfen.
const _ROADSIDE_KINDS: Array[WorldTypes.PointKind] = [
	WorldTypes.PointKind.LAMP, WorldTypes.PointKind.GIVE_WAY, WorldTypes.PointKind.STOP_SIGN,
	WorldTypes.PointKind.CITY_LIMIT, WorldTypes.PointKind.BENCH, WorldTypes.PointKind.PRIORITY,
	WorldTypes.PointKind.SPEED_LIMIT, WorldTypes.PointKind.SPEED_END,
	WorldTypes.PointKind.STREET_NAME,
]

var buildings: Array[BuildingData] = []
var points: Array[WorldPoint] = []
var bus_stops: Array[BusStop] = []
var bus_routes: Array[BusRoute] = []
## Verrohrte Bachstücke unter Straßen und Orten.
var stream_tunnels: Array[PackedVector2Array] = []
var lines: Array[LinearFeature] = []
var water_areas: Array[PackedVector2Array] = []
var building_edges: EdgeIndex = EdgeIndex.new()

var _extract: OsmExtract
var _bounds: Rect2
## Straßen, an denen Dinge aufgestellt werden (ohne Autobahn).
var _road_edges: EdgeIndex = EdgeIndex.new()
## Alle Fahrbahnen einschließlich der Autobahn.
var _carriageways: EdgeIndex = EdgeIndex.new()
var _carriageway_owners: Array[RoadSegment] = []
## Größte halbe Breite je Strecke in [member _carriageways].
var _carriageway_halves: PackedFloat32Array = []
var _road_owners: Array[RoadSegment] = []
## Kreuzungsflächen und die Bordsteine an ihren Ecken; außerhalb liegt rechts der Kante.
var _crossings: PolygonIndex = PolygonIndex.new()
var _kerbs: EdgeIndex = EdgeIndex.new()


func _init(extract: OsmExtract, bounds: Rect2) -> void:
	_extract = extract
	_bounds = bounds


func collect_buildings(areas: Array[OsmExtract.Area], ground: GroundBuilder) -> void:
	for area: OsmExtract.Area in areas:
		if area.tag("building") in ["", "no", "ruins", "slurry_tank"]:
			continue
		var ring: PackedVector2Array = _simplify(area.outer)
		if ring.size() < 3 or not _bounds.has_point(ring[0]):
			continue
		var surface: float = _signed_area(ring)
		if absf(surface) < 5.0:
			continue
		if surface > 0.0:
			# Bei nach Süden zeigender y-Achse bedeutet positiv: im Uhrzeigersinn.
			ring.reverse()
		ring = RoofOutline.square_footprint(ring)
		var building: BuildingData = BuildingData.new()
		building.footprint = ring
		building.name = area.tag("name")
		building.street = area.tag("addr:street")
		building.house_number = area.tag("addr:housenumber")
		building.variation = hash(area.id)
		building.kind = _kind_of(area, absf(surface), ground.is_commercial(ring[0]))
		building.levels = _levels_of(area, building)
		building.roof = _roof_of(area, building.kind, absf(surface))
		buildings.append(building)
		for index: int in ring.size():
			building_edges.add(ring[index], ring[(index + 1) % ring.size()], buildings.size() - 1)


## Setzt die Bodenhöhen, sobald das Gelände endgültig ist.
func ground_buildings(ground: GroundBuilder) -> void:
	for building: BuildingData in buildings:
		var levels: PackedFloat32Array = _wall_levels(building.footprint, ground)
		building.ground_height = levels[0]
		if building.kind == WorldTypes.BuildingKind.INDUSTRIAL:
			# Hallentore liegen auf Hofhöhe; bergseitig steht die Halle im Hang.
			building.floor_height = levels[floori(levels.size() * 0.5)] + 0.06
		else:
			# Am Hang ragt das Haus talseitig höher heraus, statt bergseitig zu versinken.
			building.floor_height = lerpf(levels[0], levels[-1], 0.7) + 0.25


## Geländehöhen entlang der Außenwände, aufsteigend.
static func _wall_levels(footprint: PackedVector2Array, ground: GroundBuilder) -> PackedFloat32Array:
	const SPACING: float = 5.0
	var levels: PackedFloat32Array = []
	for index: int in footprint.size():
		var a: Vector2 = footprint[index - 1]
		var b: Vector2 = footprint[index]
		var steps: int = maxi(1, roundi(a.distance_to(b) / SPACING))
		for step: int in steps:
			levels.append(ground.height_at(a.lerp(b, step / float(steps))))
	levels.sort()
	return levels


## Gehwege nur so breit, wie es die Bebauung zulässt; enge Gassen werden schmaler.
func fit_roads(segments: Array[RoadSegment], ground: GroundBuilder) -> void:
	for segment: RoadSegment in segments:
		if not segment.is_drivable():
			continue
		_detect_town(segment, ground)
		var free: Vector2 = _free_width(segment)
		var narrowest: float = minf(free.x, free.y)
		if narrowest < segment.width * 0.5 + 0.2 and not segment.bridge:
			segment.width = maxf(2.8, minf(segment.width, (narrowest - 0.2) * 2.0))
			segment.set_meta(TaperPlanner.SQUEEZED, true)
		var wanted: Vector2 = _wanted_sidewalks(segment)
		var half: float = segment.width * 0.5 + 0.05
		segment.sidewalk_left = _usable(minf(wanted.x, free.x - half))
		segment.sidewalk_right = _usable(minf(wanted.y, free.y - half))


func collect_lines(ground: GroundBuilder) -> void:
	for way: OsmExtract.Way in _extract.ways.values():
		if way.tag("waterway") in ["stream", "ditch", "drain", "river"] and way.tag("tunnel") not in ["", "no"]:
			var tunnel: PackedVector2Array = _extract.line_of(way)
			if tunnel.size() > 1:
				stream_tunnels.append(tunnel)
		var kind: int = _line_kind(way)
		if kind < 0:
			continue
		var line: PackedVector2Array = _extract.line_of(way)
		var current: PackedVector3Array = []
		for point: Vector2 in line:
			if _bounds.has_point(point):
				current.append(Vector3(point.x, ground.height_at(point), point.y))
			else:
				_add_line(kind, current, way)
				current = []
		_add_line(kind, current, way)


func collect_points(ground: GroundBuilder) -> void:
	for id: int in _extract.node_tags:
		var tags: Dictionary = _extract.node_tags[id]
		var position: Vector2 = _extract.positions[id]
		if not _bounds.has_point(position):
			continue
		if tags.get("natural", "") == "tree":
			add_point(WorldTypes.PointKind.TREE, position, Vector2.ZERO, ground)
		elif tags.get("amenity", "") == "bench":
			add_point(WorldTypes.PointKind.BENCH, position, toward_road(position), ground)
		elif tags.get("power", "") == "tower":
			add_point(WorldTypes.PointKind.POWER_TOWER, position, Vector2.ZERO, ground)
		elif tags.get("power", "") == "pole":
			add_point(WorldTypes.PointKind.POWER_POLE, position, Vector2.ZERO, ground)
		elif tags.get("man_made", "") == "mast":
			add_point(WorldTypes.PointKind.RADIO_MAST, position, Vector2.ZERO, ground)
		elif tags.get("highway", "") == "crossing":
			var type: String = tags.get("crossing", tags.get("crossing_ref", ""))
			add_point(WorldTypes.PointKind.CROSSING, position, _road_direction(position), ground, type)
		elif tags.get("traffic_sign", "") == "city_limit":
			_add_city_limit(position, ground)
	for way: OsmExtract.Way in _extract.ways.values():
		if way.tag("natural") == "tree_row":
			for spot: Vector2 in _spaced(_extract.line_of(way), _TREE_ROW_SPACING):
				if _bounds.has_point(spot):
					add_point(WorldTypes.PointKind.TREE, spot, Vector2.ZERO, ground)


func index_roads(segments: Array[RoadSegment], junctions: Array[RoadJunction]) -> void:
	for segment: RoadSegment in segments:
		if not segment.is_drivable():
			continue
		_index_segment(segment, _carriageways, _carriageway_owners)
		var halves: PackedFloat32Array = segment.halves()
		for index: int in range(1, halves.size()):
			_carriageway_halves.append(maxf(halves[index - 1], halves[index]))
		if segment.road_class != WorldTypes.RoadClass.MOTORWAY:
			_index_segment(segment, _road_edges, _road_owners)
	for number: int in junctions.size():
		_crossings.add(RoadCorridors.of_junction(junctions[number], 0.0)[0], number)
		for corner: PackedVector3Array in junctions[number].corners:
			for index: int in range(1, corner.size()):
				_kerbs.add(
					Vector2(corner[index - 1].x, corner[index - 1].z),
					Vector2(corner[index].x, corner[index].z), number
				)


static func _index_segment(
	segment: RoadSegment, edges: EdgeIndex, owners: Array[RoadSegment]
) -> void:
	for index: int in range(1, segment.points.size()):
		var a: Vector3 = segment.points[index - 1]
		var b: Vector3 = segment.points[index]
		edges.add(Vector2(a.x, a.z), Vector2(b.x, b.z), owners.size())
	owners.append(segment)


## Straßenlaternen und Vorfahrtschilder entlang des Netzes.
func furnish_roads(segments: Array[RoadSegment], ground: GroundBuilder) -> void:
	for segment: RoadSegment in segments:
		if not segment.is_drivable() or segment.bridge:
			continue
		var town_road: bool = (
			segment.in_town
			and segment.road_class >= WorldTypes.RoadClass.MAIN
			and segment.road_class <= WorldTypes.RoadClass.LIVING
		)
		if segment.lit or town_road:
			_add_lamps(segment, ground)
		if segment.yields_at_start:
			add_junction_sign(segment, true, _yield_kind(segment, true), 1.0, ground)
		if segment.yields_at_end:
			add_junction_sign(segment, false, _yield_kind(segment, false), 1.0, ground)


func collect_bus_stops(segments: Array[RoadSegment], ground: GroundBuilder) -> void:
	var tracer: RouteTracer = RouteTracer.new(_extract, _bounds, segments)
	var routes: Dictionary[OsmExtract.Relation, BusRoute] = {}
	# Je Mast die Fahrspuren der Linien, die ihn bedienen: 1 in Richtung der Punkte, 2 dagegen.
	var lanes: Dictionary[int, Dictionary] = {}
	for relation: OsmExtract.Relation in _extract.relations.values():
		if relation.tag("route") != "bus" or not relation.tag("network:metadata").is_empty():
			continue
		var route: BusRoute = _create_route(relation)
		tracer.trace(relation, route)
		routes[relation] = route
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
			indices[id] = _add_bus_stop(id, tags, served, ground)
	for relation: OsmExtract.Relation in routes:
		_link_stops(relation, routes[relation], indices)


static func _stops_of(relation: OsmExtract.Relation) -> PackedInt64Array:
	var result: PackedInt64Array = []
	for member: Array in relation.members:
		if member[0] == "node":
			var id: int = member[1]
			result.append(id)
	return result


## Nächster Straßenpunkt: [position, Richtung, Abschnitt] oder leer.
func _nearest_road(position: Vector2, radius: float = 40.0) -> Array:
	var best: float = radius
	var result: Array = []
	for edge: int in _road_edges.near(position, radius):
		var a: Vector2 = _road_edges.starts[edge]
		var b: Vector2 = _road_edges.ends[edge]
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(position, a, b)
		var distance: float = closest.distance_to(position)
		var segment: RoadSegment = _road_owners[_road_edges.owners[edge]]
		if segment.road_class == WorldTypes.RoadClass.SERVICE:
			distance += 8.0
		if distance < best:
			best = distance
			result = [closest, (b - a).normalized(), segment]
	return result


## Halbe Fahrbahnbreite an der Stelle, die [param place] am nächsten liegt.
static func _half_at(segment: RoadSegment, place: Vector2) -> float:
	var halves: PackedFloat32Array = segment.halves()
	var best: float = INF
	var result: float = segment.width * 0.5
	for index: int in range(1, halves.size()):
		var a: Vector2 = Vector2(segment.points[index - 1].x, segment.points[index - 1].z)
		var b: Vector2 = Vector2(segment.points[index].x, segment.points[index].z)
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(place, a, b)
		var distance: float = closest.distance_to(place)
		if distance < best:
			best = distance
			result = lerpf(halves[index - 1], halves[index], a.distance_to(closest) / maxf(a.distance_to(b), 0.001))
	return result


func _add_bus_stop(id: int, tags: Dictionary, lanes: Dictionary, ground: GroundBuilder) -> int:
	var position: Vector2 = _extract.positions[id]
	var stop: BusStop = BusStop.new()
	stop.osm_id = id
	stop.name = tags.get("name", "")
	# Etwa „Plaidter Straße, Ochtendung“.
	var full_name: String = tags.get("ref_name", "")
	stop.village = full_name.get_slice(", ", 1) if ", " in full_name else ""
	stop.shelter = tags.get("shelter", "") == "yes"
	stop.bench = tags.get("bench", "") == "yes" or stop.shelter
	var road: Array = _nearest_road(position)
	if not road.is_empty():
		var center: Vector2 = road[0]
		var direction: Vector2 = road[1]
		var segment: RoadSegment = road[2]
		var right: Vector2 = Vector2(-direction.y, direction.x)
		var side: float = 1.0 if (position - center).dot(right) >= 0.0 else -1.0
		var walk: float = segment.sidewalk_right if side > 0.0 else segment.sidewalk_left
		stop.facing = -right * side
		position = center - stop.facing * _half_at(segment, center)
		var placer: StopPlacer = StopPlacer.new(_road_edges, _road_owners)
		var spot: StopPlacer.Spot = placer.find_on_lanes(_extract.positions[id], lanes)
		if spot == null:
			spot = placer.find(position, stop.facing)
		if spot != null:
			position = spot.position
			stop.facing = spot.facing
			walk = spot.segment.sidewalk_right if spot.side > 0.0 else spot.segment.sidewalk_left
		position -= stop.facing * minf(0.6, maxf(walk - 0.3, 0.6))
	for index: int in bus_stops.size():
		var other: BusStop = bus_stops[index]
		var there: Vector2 = Vector2(other.position.x, other.position.z)
		if there.distance_to(position) < _SAME_STOP_DISTANCE and other.facing.dot(stop.facing) > 0.5:
			if other.name.is_empty():
				other.name = stop.name
			if other.village.is_empty():
				other.village = stop.village
			return index
	stop.position = Vector3(position.x, ground.height_at(position), position.y)
	bus_stops.append(stop)
	return bus_stops.size() - 1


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
	bus_routes.append(route)
	for stop: int in route.stops:
		if route.line not in bus_stops[stop].lines:
			bus_stops[stop].lines.append(route.line)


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


func _add_lamps(segment: RoadSegment, ground: GroundBuilder) -> void:
	var flat: PackedVector2Array = []
	for point: Vector3 in segment.points:
		flat.append(Vector2(point.x, point.z))
	var on_right: bool = hash(segment.name) % 2 == 0
	for spot: Vector2 in _spaced(flat, _LAMP_SPACING, 9.0):
		var road: Array = _nearest_road(spot, 5.0)
		if road.is_empty():
			continue
		var direction: Vector2 = road[1]
		var side: Vector2 = Vector2(-direction.y, direction.x) * (1.0 if on_right else -1.0)
		var walk: float = segment.sidewalk_right if on_right else segment.sidewalk_left
		# Am liebsten hinter dem Gehweg, damit ausschwenkende Busse vorbeikommen.
		for gap: float in [maxf(walk + 0.15, 0.9), maxf(walk - 0.25, 0.5)] as Array[float]:
			var position: Vector2 = spot + side * (_half_at(segment, spot) + gap)
			if is_free(position, 0.4):
				add_point(WorldTypes.PointKind.LAMP, position, -side, ground)
				break


## Schild rechts der Fahrbahn, [param setback] Meter vor der Kreuzungsfläche. Zwischen Schildkante
## und Bordstein bleibt ein halber Meter für ausschwenkende Busse.
func add_junction_sign(
	segment: RoadSegment, at_start: bool, kind: WorldTypes.PointKind, setback: float,
	ground: GroundBuilder
) -> void:
	const POLE_GAP: float = 0.95
	var points_in: PackedVector3Array = segment.points
	var trim: float = segment.start_trim if at_start else segment.end_trim
	var travelled: float = 0.0
	var count: int = points_in.size()
	for step: int in range(1, count):
		var a: Vector3 = points_in[step - 1 if at_start else count - step]
		var b: Vector3 = points_in[step if at_start else count - step - 1]
		var part: float = a.distance_to(b)
		if travelled + part >= trim + setback:
			var at: Vector3 = a.lerp(b, (trim + setback - travelled) / part)
			var outward: Vector2 = Vector2(b.x - a.x, b.z - a.z).normalized()
			# Rechts aus Sicht des auf die Kreuzung zufahrenden Fahrzeugs.
			var right: Vector2 = Vector2(outward.y, -outward.x)
			var half: float = _half_at(segment, Vector2(at.x, at.z))
			var position: Vector2 = Vector2(at.x, at.z) + right * (half + POLE_GAP)
			if is_free(position, 0.3):
				add_point(kind, position, outward, ground)
			return
		travelled += part


func _add_city_limit(position: Vector2, ground: GroundBuilder) -> void:
	var road: Array = _nearest_road(position)
	if road.is_empty():
		return
	var center: Vector2 = road[0]
	var direction: Vector2 = road[1]
	var segment: RoadSegment = road[2]
	var village: String = ""
	var village_position: Vector2 = Vector2.ZERO
	var best: float = INF
	for id: int in _extract.node_tags:
		var tags: Dictionary = _extract.node_tags[id]
		if tags.get("place", "") == "village":
			var distance: float = _extract.positions[id].distance_to(position)
			if distance < best:
				best = distance
				village = tags.get("name", "")
				village_position = _extract.positions[id]
	# Fahrtrichtung in den Ort hinein; das Schild blickt dem Verkehr entgegen.
	if (village_position - center).dot(direction) < 0.0:
		direction = -direction
	var right: Vector2 = Vector2(-direction.y, direction.x)
	add_point(
		WorldTypes.PointKind.CITY_LIMIT, center + right * (_half_at(segment, center) + 1.6),
		-direction, ground, village
	)


func add_point(
	kind: WorldTypes.PointKind, position: Vector2, facing: Vector2, ground: GroundBuilder,
	text: String = ""
) -> void:
	if kind in _ROADSIDE_KINDS:
		position = beside_roads(
			position, _LAMP_CORNER_GAP if kind == WorldTypes.PointKind.LAMP else _CORNER_GAP
		)
		if position == Vector2.INF:
			return
	var point: WorldPoint = WorldPoint.new()
	point.kind = kind
	point.position = Vector3(position.x, ground.height_at(position), position.y)
	point.facing = facing
	point.text = text
	points.append(point)


## Wie [method off_roads], aber nur außerhalb von Gebäuden.
func beside_roads(position: Vector2, corner_gap: float = _CORNER_GAP) -> Vector2:
	var moved: Vector2 = off_roads(position, corner_gap)
	return Vector2.INF if moved != Vector2.INF and _is_in_building(moved) else moved


## Schiebt eine Stelle von der Fahrbahn an deren Rand, an Kreuzungen mindestens
## [param corner_gap] Meter vom Bordstein weg. Liefert [constant Vector2.INF], wenn dort kein
## Platz ist.
func off_roads(position: Vector2, corner_gap: float = _CORNER_GAP) -> Vector2:
	const ATTEMPTS: int = 6
	for _attempt: int in ATTEMPTS:
		var moved: Vector2 = _off_carriageway(position)
		if moved == position:
			moved = _off_crossing(position, corner_gap)
		if moved == position:
			return position
		position = moved
	return Vector2.INF


func _off_carriageway(position: Vector2) -> Vector2:
	for edge: int in _carriageways.near(position, 9.0):
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
			position, _carriageways.starts[edge], _carriageways.ends[edge]
		)
		var half: float = _carriageway_halves[edge]
		if closest.distance_to(position) < half + 0.05:
			return closest + closest.direction_to(position) * (half + _ROADSIDE_GAP)
	return position


## Ausschwenkende Busse überstreichen die Ecken; dort bleibt mehr Platz als an gerader Strecke.
func _off_crossing(position: Vector2, corner_gap: float) -> Vector2:
	const REACH: float = 12.0
	const ROUNDING: float = 0.01
	var is_inside: bool = _crossings.has(position)
	var best: float = REACH if is_inside else corner_gap - ROUNDING
	var result: Vector2 = position
	for edge: int in _kerbs.near(position, best):
		var a: Vector2 = _kerbs.starts[edge]
		var b: Vector2 = _kerbs.ends[edge]
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(position, a, b)
		var distance: float = closest.distance_to(position)
		if distance >= best or a.is_equal_approx(b):
			continue
		var out: Vector2 = Vector2(a.y - b.y, b.x - a.x).normalized()
		if ((position - closest).dot(out) > 0.0) == is_inside:
			continue
		best = distance
		result = closest + out * corner_gap
	return result


func _is_in_building(position: Vector2) -> bool:
	const LARGEST_WALL_DISTANCE: float = 60.0
	var tested: Dictionary[int, bool] = {}
	for edge: int in building_edges.near(position, LARGEST_WALL_DISTANCE):
		var owner: int = building_edges.owners[edge]
		if tested.has(owner):
			continue
		tested[owner] = true
		if Geometry2D.is_point_in_polygon(position, buildings[owner].footprint):
			return true
	return false


## Stoppschild, wo OSM eines verzeichnet, sonst „Vorfahrt gewähren“.
func _yield_kind(segment: RoadSegment, at_start: bool) -> WorldTypes.PointKind:
	var end: Vector3 = segment.points[0] if at_start else segment.points[-1]
	for id: int in _extract.node_tags:
		var tags: Dictionary = _extract.node_tags[id]
		if tags.get("highway", "") != "stop":
			continue
		var place: Vector2 = _extract.positions[id]
		if place.distance_to(Vector2(end.x, end.z)) > _STOP_NODE_REACH:
			continue
		for index: int in range(1, segment.points.size()):
			var a: Vector3 = segment.points[index - 1]
			var b: Vector3 = segment.points[index]
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
				place, Vector2(a.x, a.z), Vector2(b.x, b.z)
			)
			if closest.distance_to(place) < 1.0:
				return WorldTypes.PointKind.STOP_SIGN
	return WorldTypes.PointKind.GIVE_WAY


func toward_road(position: Vector2) -> Vector2:
	var road: Array = _nearest_road(position)
	if road.is_empty():
		return Vector2.DOWN
	var center: Vector2 = road[0]
	return (center - position).normalized()


func _road_direction(position: Vector2) -> Vector2:
	var road: Array = _nearest_road(position)
	return road[1] if not road.is_empty() else Vector2.ZERO


func is_free(position: Vector2, distance: float) -> bool:
	for edge: int in building_edges.near(position, distance):
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
			position, building_edges.starts[edge], building_edges.ends[edge]
		)
		if closest.distance_to(position) < distance:
			return false
	return true


func _detect_town(segment: RoadSegment, ground: GroundBuilder) -> void:
	var inside: int = 0
	for point: Vector3 in segment.points:
		var place: Vector2 = Vector2(point.x, point.z)
		if ground.is_built_up(place) or not is_free(place, _TOWN_BUILDING_DISTANCE):
			inside += 1
	segment.in_town = (
		segment.road_class > WorldTypes.RoadClass.LINK and inside * 2 > segment.points.size()
	)
	if segment.speed_limit == 0:
		match segment.road_class:
			WorldTypes.RoadClass.MOTORWAY:
				segment.speed_limit = 130
			WorldTypes.RoadClass.LIVING:
				segment.speed_limit = 7
			_:
				segment.speed_limit = 50 if segment.in_town else 100


## Freier Abstand von der Mittellinie zur nächsten Hauswand links (x) und rechts (y).
func _free_width(segment: RoadSegment) -> Vector2:
	const REACH: float = 12.0
	var free: Vector2 = Vector2(REACH, REACH)
	for index: int in range(1, segment.points.size()):
		var a: Vector2 = Vector2(segment.points[index - 1].x, segment.points[index - 1].z)
		var b: Vector2 = Vector2(segment.points[index].x, segment.points[index].z)
		var direction: Vector2 = (b - a).normalized()
		for edge: int in building_edges.near((a + b) * 0.5, REACH):
			var pair: PackedVector2Array = Geometry2D.get_closest_points_between_segments(
				a, b, building_edges.starts[edge], building_edges.ends[edge]
			)
			var offset: Vector2 = pair[1] - pair[0]
			var side: float = offset.dot(Vector2(-direction.y, direction.x))
			# Häuser vor Kopf (Straßenende) begrenzen die Breite nicht.
			if absf(side) < offset.length() * 0.7:
				continue
			if side < 0.0:
				free.x = minf(free.x, offset.length())
			else:
				free.y = minf(free.y, offset.length())
	return free


static func _wanted_sidewalks(segment: RoadSegment) -> Vector2:
	const WIDTH: float = 1.6
	match segment.get_meta(&"sidewalk", "") as String:
		"both", "yes": return Vector2(WIDTH, WIDTH)
		"left": return Vector2(WIDTH, 0.0)
		"right": return Vector2(0.0, WIDTH)
		"no", "none", "separate": return Vector2.ZERO
	var typical: bool = segment.road_class in [
		WorldTypes.RoadClass.MAIN, WorldTypes.RoadClass.MINOR, WorldTypes.RoadClass.LOCAL
	]
	return Vector2(WIDTH, WIDTH) if segment.in_town and typical else Vector2.ZERO


static func _usable(width: float) -> float:
	return width if width >= 0.6 else 0.0


static func _kind_of(
	area: OsmExtract.Area, surface: float, is_commercial: bool
) -> WorldTypes.BuildingKind:
	if area.tag("amenity") == "place_of_worship":
		return WorldTypes.BuildingKind.CHURCH
	if _KINDS.has(area.tag("building")):
		return _KINDS[area.tag("building")]
	if not area.tag("addr:housenumber").is_empty():
		if surface > 700.0 or (is_commercial and surface > 300.0):
			return WorldTypes.BuildingKind.INDUSTRIAL
		return WorldTypes.BuildingKind.HOUSE
	if surface < 24.0:
		return WorldTypes.BuildingKind.SHED
	if surface < 55.0:
		return WorldTypes.BuildingKind.GARAGE
	if is_commercial or surface > 900.0:
		return WorldTypes.BuildingKind.INDUSTRIAL
	return WorldTypes.BuildingKind.FARM


static func _levels_of(area: OsmExtract.Area, building: BuildingData) -> int:
	if area.tag("building:levels").is_valid_float():
		return clampi(roundi(area.tag("building:levels").to_float()), 1, 12)
	match building.kind:
		WorldTypes.BuildingKind.HOUSE:
			return 1 if posmod(building.variation, 10) < 4 else 2
		WorldTypes.BuildingKind.APARTMENTS:
			return 3
		WorldTypes.BuildingKind.INDUSTRIAL, WorldTypes.BuildingKind.PUBLIC:
			return 2
	return 1


static func _roof_of(
	area: OsmExtract.Area, kind: WorldTypes.BuildingKind, surface: float
) -> WorldTypes.RoofShape:
	match area.tag("roof:shape"):
		"flat": return WorldTypes.RoofShape.FLAT
		"gabled", "half-hipped", "gambrel", "saltbox": return WorldTypes.RoofShape.GABLED
		"hipped", "pyramidal", "mansard": return WorldTypes.RoofShape.HIPPED
		"skillion": return WorldTypes.RoofShape.SHED
	match kind:
		WorldTypes.BuildingKind.GARAGE, WorldTypes.BuildingKind.CANOPY:
			return WorldTypes.RoofShape.FLAT
		WorldTypes.BuildingKind.INDUSTRIAL, WorldTypes.BuildingKind.PUBLIC:
			return WorldTypes.RoofShape.FLAT if surface > 350.0 else WorldTypes.RoofShape.GABLED
		WorldTypes.BuildingKind.SHED:
			return WorldTypes.RoofShape.SHED
	return WorldTypes.RoofShape.HIPPED if posmod(hash(area.id), 9) == 0 else WorldTypes.RoofShape.GABLED


## Entfernt doppelte und auf einer Geraden liegende Eckpunkte.
static func _simplify(ring: PackedVector2Array) -> PackedVector2Array:
	var result: PackedVector2Array = []
	var count: int = ring.size()
	for index: int in count:
		var previous: Vector2 = result[-1] if not result.is_empty() else ring[index - 1]
		var point: Vector2 = ring[index]
		var next: Vector2 = ring[(index + 1) % count]
		if point.distance_to(previous) < 0.15:
			continue
		if absf((point - previous).angle_to(next - point)) > 0.035:
			result.append(point)
	return result


static func _signed_area(ring: PackedVector2Array) -> float:
	var total: float = 0.0
	var previous: Vector2 = ring[-1]
	for point: Vector2 in ring:
		total += previous.cross(point)
		previous = point
	return total * 0.5


static func _line_kind(way: OsmExtract.Way) -> int:
	if way.tag("tunnel") not in ["", "no"]:
		return -1
	match way.tag("waterway"):
		"river", "stream", "ditch", "drain", "canal":
			return WorldTypes.LineKind.STREAM
	match way.tag("barrier"):
		"fence": return WorldTypes.LineKind.FENCE
		"wall", "retaining_wall", "city_wall": return WorldTypes.LineKind.WALL
		"hedge": return WorldTypes.LineKind.HEDGE
	match way.tag("power"):
		"line": return WorldTypes.LineKind.POWER_MAJOR
		"minor_line": return WorldTypes.LineKind.POWER_MINOR
	return -1


func _add_line(kind: int, line: PackedVector3Array, way: OsmExtract.Way) -> void:
	if line.size() < 2:
		return
	var feature: LinearFeature = LinearFeature.new()
	feature.kind = kind as WorldTypes.LineKind
	feature.points = line
	if feature.kind == WorldTypes.LineKind.STREAM:
		match way.tag("waterway"):
			"river": feature.width = 7.0
			"stream", "canal": feature.width = 1.6
			_: feature.width = 0.8
		if way.tag("width").is_valid_float():
			feature.width = clampf(way.tag("width").to_float(), 0.5, 30.0)
	lines.append(feature)


static func _spaced(
	line: PackedVector2Array, spacing: float, first: float = 0.0
) -> PackedVector2Array:
	var result: PackedVector2Array = []
	var next: float = first
	var travelled: float = 0.0
	for index: int in range(1, line.size()):
		var length: float = line[index - 1].distance_to(line[index])
		while next <= travelled + length and length > 0.0:
			result.append(line[index - 1].lerp(line[index], (next - travelled) / length))
			next += spacing
		travelled += length
	return result
