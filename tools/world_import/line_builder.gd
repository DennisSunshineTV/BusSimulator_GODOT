class_name LineBuilder
extends RefCounted
## Baut aus den Linienwegen der Karte fahrbare Linien: Fahrspur, Haltepunkte und Fahrplan.

## Auslauf vor dem ersten und nach dem letzten Halt.
const _LEAD: float = 60.0
const _TAIL: float = 40.0
## Weiter liegt kein Bordstein neben der Fahrspur.
const _REACH: float = 7.0
const _USUAL_INTERVAL: int = 60
const _BUSY_INTERVAL: int = 30
## Ab so vielen Halten gilt eine Linie als Hauptlinie mit dichterem Takt.
const _BUSY_STOPS: int = 8
## Mehr Threads bremsen sich über gemeinsame Objekte gegenseitig aus.
const _THREADS: int = 5
## Linien, die mit Hin- und Rückweg zusammen kürzer sind, streifen das Gebiet nur und bleiben weg.
const _LEAST_LENGTH: float = 6000.0

var _world: WorldData
var _index: WorldIndex
var _platforms: Dictionary[BusStop, StopPlatform] = {}


## Baut die Linien und räumt ihnen den Weg frei; die Welt ist danach zu speichern.
static func save(world: WorldData) -> Error:
	const ROUNDS: int = 3
	var index: WorldIndex = WorldIndex.create(world)
	var network: LineNetwork = build(world, index)
	var clearer: SweepClearer = SweepClearer.new(world, index, network.routes)
	# Haben die Häuser Platz gemacht, verlaufen die Linien wieder näher an der Straßenmitte.
	for _round: int in ROUNDS:
		var houses: int = HouseShifter.new(clearer, index).shift(world.buildings)
		print("Aus engen Gassen gerückt: %d Häuser" % houses)
		if houses == 0:
			break
		index = WorldIndex.create(world)
		network = build(world, index)
		clearer = SweepClearer.new(world, index, network.routes)
	clearer.clear()
	print("Im Schwenkbereich der Busse: %d Dinge verrückt, %d entfernt" % [clearer.moved, clearer.removed])
	for route: LineRoute in network.routes:
		print("%s → %s: %.1f km, %d Halte, %d min, %d Abfahrten ab %s" % [
			route.line, route.destination, route.length() / 1000.0, route.stops.size(), route.duration(),
			route.departures.size(), Timetable.clock_text(route.departures[0])
		])
	return ResourceSaver.save(network, LineNetwork.PATH, ResourceSaver.FLAG_COMPRESS)


static func build(world: WorldData, index: WorldIndex) -> LineNetwork:
	var builder: LineBuilder = LineBuilder.new()
	builder._world = world
	builder._index = index
	for platforms: Array in index.platforms.values():
		for platform: StopPlatform in platforms:
			builder._platforms[platform.stop] = platform
	var network: LineNetwork = LineNetwork.new()
	var chosen: Array[BusRoute] = builder._both_ways()
	var busy: Dictionary[String, bool] = {}
	for route: BusRoute in chosen:
		busy[route.line] = busy.get(route.line, false) or route.stops.size() >= _BUSY_STOPS
	var results: Array[LineRoute] = []
	results.resize(chosen.size())
	var work: Callable = func(number: int) -> void:
		results[number] = builder._build_route(chosen[number])
	WorkerThreadPool.wait_for_group_task_completion(
		WorkerThreadPool.add_group_task(work, results.size(), _THREADS)
	)
	for number: int in results.size():
		var route: BusRoute = chosen[number]
		var result: LineRoute = results[number]
		if result.stops.size() < 2:
			printerr("Linie %s nach %s hat keine zwei Halte." % [route.line, route.destination])
			continue
		Timetable.plan_stops(result)
		var usual: int = _BUSY_INTERVAL if busy[route.line] else _USUAL_INTERVAL
		result.departures = Timetable.departures(
			result, route.interval if route.interval > 0 else usual, route.first_hour, route.last_hour
		)
		network.routes.append(result)
	return network


## Hin- und Rückweg jeder Linie. Von mehreren Fahrtvarianten bleibt die mit den meisten Halten.
func _both_ways() -> Array[BusRoute]:
	var variants: Dictionary[String, Array] = {}
	for route: BusRoute in _world.bus_routes:
		if route.stops.size() < 2 or route.destination.is_empty():
			continue
		var known: Array = variants.get_or_add(route.line, [])
		known.append(route)
	var result: Array[BusRoute] = []
	for line: String in variants:
		var routes: Array = variants[line]
		routes.sort_custom(func(a: BusRoute, b: BusRoute) -> bool: return a.stops.size() > b.stops.size())
		var there: BusRoute = routes[0]
		for back: BusRoute in routes:
			if _is_reverse(there, back) and _length(there) + _length(back) > _LEAST_LENGTH:
				result.append_array([there, back])
				break
	return result


## Ob [param back] dort beginnt, wo [param there] endet.
func _is_reverse(there: BusRoute, back: BusRoute) -> bool:
	var first: Vector3 = _world.bus_stops[back.stops[0]].position
	return (
		first.distance_to(_world.bus_stops[there.stops[-1]].position)
		< first.distance_to(_world.bus_stops[there.stops[0]].position)
	)


func _length(route: BusRoute) -> float:
	var total: float = 0.0
	for number: int in route.segments:
		total += _index.geometries[number].length()
	return total


func _build_route(route: BusRoute) -> LineRoute:
	var result: LineRoute = LineRoute.new()
	result.line = route.line
	result.origin = route.origin
	result.destination = route.destination
	result.via = route.via
	var legs: Array[LanePath.Leg] = []
	for number: int in route.segments.size():
		legs.append(LanePath.Leg.new(
			_index.geometries[route.segments[number]], route.forwards[number] == 1
		))
	var lane: LanePath = LanePath.over(legs, _index)
	result.path = lane.points
	result.limits = lane.limits
	result.distances = _distances(lane.points)
	_add_stops(route, result)
	lane.shift(_docking(result))
	LaneFitter.fit(lane, _index)
	result.path = lane.points
	result.distances = _distances(lane.points)
	result.stops.clear()
	_add_stops(route, result)
	if result.stops.size() > 1:
		_trim(result)
	return result


## Seitlicher Versatz, mit dem der Bus an jeder Haltestelle dicht am Bordstein steht.
static func _docking(route: LineRoute) -> PackedFloat32Array:
	const GAP: float = 0.2
	const BEFORE: float = 9.0
	const AFTER: float = 3.0
	const RAMP: float = 16.0
	var result: PackedFloat32Array = []
	result.resize(route.path.size())
	for stop: LineStop in route.stops:
		var place: Vector3 = route.point_at(stop.distance)
		var kerb: float = Vector2(place.x, place.z).distance_to(Vector2(stop.kerb.x, stop.kerb.z))
		var room: float = kerb - BusSpec.WIDTH * 0.5 - GAP
		for index: int in route.path.size():
			var along: float = route.distances[index] - stop.distance
			var away: float = maxf(maxf(-BEFORE - along, along - AFTER), 0.0)
			if away < RAMP:
				result[index] = room * smoothstep(RAMP, 0.0, away)
	return result


static func _distances(path: PackedVector3Array) -> PackedFloat32Array:
	var result: PackedFloat32Array = [0.0]
	for index: int in range(1, path.size()):
		result.append(result[-1] + path[index - 1].distance_to(path[index]))
	return result


func _add_stops(route: BusRoute, target: LineRoute) -> void:
	var from: float = 0.0
	for number: int in route.stops:
		var source: BusStop = _world.bus_stops[number]
		var platform: StopPlatform = _platforms.get(source)
		if platform == null:
			print("Linie %s: %s hat keinen Warteplatz" % [route.line, source.name])
			continue
		var kerb: Vector3 = platform.geometry.sample(
			platform.door, platform.side * platform.geometry.half_at(platform.door)
		)
		var distance: float = _find(target, kerb, source.facing, from)
		if distance < 0.0:
			print("Linie %s nach %s: %s liegt nicht am Weg" % [route.line, route.destination, source.name])
			continue
		var stop: LineStop = LineStop.new()
		stop.number = number
		stop.name = source.name
		stop.village = source.village
		stop.distance = distance
		stop.kerb = kerb
		target.stops.append(stop)
		from = distance


## Erste Stelle ab [param from], an der der Bordstein rechts neben der Linie liegt, sonst -1.
static func _find(route: LineRoute, kerb: Vector3, facing: Vector2, from: float) -> float:
	const SAME_WAY: float = 0.6
	var travel: Vector2 = Vector2(-facing.y, facing.x)
	var place: Vector2 = Vector2(kerb.x, kerb.z)
	var best: float = _REACH
	var result: float = -1.0
	for index: int in range(1, route.path.size()):
		if route.distances[index] < from:
			continue
		var a: Vector2 = Vector2(route.path[index - 1].x, route.path[index - 1].z)
		var b: Vector2 = Vector2(route.path[index].x, route.path[index].z)
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(place, a, b)
		var gap: float = closest.distance_to(place)
		if gap < best and (b - a).normalized().dot(travel) > SAME_WAY:
			best = gap
			result = route.distances[index - 1] + a.distance_to(closest)
		elif result >= 0.0 and gap > _REACH * 3.0:
			break
	return result


static func _trim(route: LineRoute) -> void:
	var first: int = maxi(route.index_at(route.stops[0].distance - _LEAD) - 1, 0)
	var last: int = route.index_at(route.stops[-1].distance + _TAIL)
	var offset: float = route.distances[first]
	route.path = route.path.slice(first, last + 1)
	route.limits = route.limits.slice(first, last + 1)
	route.distances = route.distances.slice(first, last + 1)
	for index: int in route.distances.size():
		route.distances[index] -= offset
	for stop: LineStop in route.stops:
		stop.distance -= offset
