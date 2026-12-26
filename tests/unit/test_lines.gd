extends TestCase
## Prüft Linien, Fahrpläne und Fahrgastaufkommen.

var _network: LineNetwork = LineNetwork.shared()


func _main_route() -> LineRoute:
	return _network.directions("350")[0]


func test_every_line_runs_both_ways() -> void:
	var most: int = 1000
	for line: String in _network.lines():
		var stops: int = 0
		for route: LineRoute in _network.directions(line):
			stops = maxi(stops, route.stops.size())
		check(stops <= most, "Linie %s steht nach ihrer Bedeutung" % line)
		most = stops
	for line: String in ["350", "331", "332", "330"] as Array[String]:
		check(line in _network.lines(), "Linie %s fährt" % line)
	check(_network.lines().size() >= 10, "Linien: %s" % _network.lines())
	for line: String in _network.lines():
		check_equal(_network.directions(line).size(), 2, "Richtungen der Linie %s" % line)
		for route: LineRoute in _network.directions(line):
			check(_network.reverse_of(route) != route, "Gegenrichtung von %s" % route.title())
			check(not route.destination.is_empty(), "Ziel der Linie %s" % line)


## Schilder, Laternen und Bänke rückt der Weltimport aus dem Bereich, über den ein Bus schwenkt.
func test_nothing_stands_where_buses_swing() -> void:
	var world: WorldData = load(WorldData.PATH)
	var clearer: SweepClearer = SweepClearer.new(world, WorldIndex.create(world), _network.routes)
	clearer.clear()
	check_equal(clearer.moved + clearer.removed, 0, "Gegenstände im Weg der Busse")


func test_paths_are_smooth() -> void:
	for route: LineRoute in _network.routes:
		check_equal(route.limits.size(), route.path.size(), "Tempolimits von %s" % route.title())
		check_equal(route.seconds.size(), route.path.size(), "Fahrzeiten von %s" % route.title())
		for index: int in range(2, route.path.size()):
			var before: Vector3 = route.path[index - 1] - route.path[index - 2]
			var after: Vector3 = route.path[index] - route.path[index - 1]
			if after.length() > 5.0:
				check(false, "%s springt bei %s" % [route.title(), route.path[index]])
				return
			var turn: float = absf(Vector2(before.x, before.z).angle_to(Vector2(after.x, after.z)))
			if turn > deg_to_rad(60.0):
				check(false, "%s knickt um %.0f° bei %s" % [route.title(), rad_to_deg(turn), route.path[index]])
				return


func test_stops_lie_at_the_right_kerb() -> void:
	for route: LineRoute in _network.routes:
		var last: float = -1.0
		for stop: LineStop in route.stops:
			check(stop.distance > last, "%s: %s in Reihenfolge" % [route.title(), stop.name])
			last = stop.distance
			var place: Vector3 = route.point_at(stop.distance)
			var ahead: Vector2 = route.heading_at(stop.distance)
			var away: Vector2 = Vector2(stop.kerb.x - place.x, stop.kerb.z - place.z)
			var right: float = away.dot(Vector2(-ahead.y, ahead.x))
			check(right > 0.9 and right < 4.0, "%s: Bordstein bei %s %.1f m rechts" % [
				route.title(), stop.name, right
			])
			check(not stop.name.is_empty(), "Name an %s" % stop.kerb)


func test_timetable_is_realistic() -> void:
	for route: LineRoute in _network.routes:
		check_equal(route.stops[0].minute, 0, "%s beginnt bei null" % route.title())
		for index: int in range(1, route.stops.size()):
			var minutes: int = route.stops[index].minute - route.stops[index - 1].minute
			var meters: float = route.stops[index].distance - route.stops[index - 1].distance
			check(minutes >= 1, "%s: Zeit bis %s" % [route.title(), route.stops[index].name])
			var speed: float = meters * 0.06 / minutes
			check(speed < 65.0, "%s: %.0f km/h bis %s" % [route.title(), speed, route.stops[index].name])
		check(route.departures.size() >= 8, "%s fährt oft genug" % route.title())
	var route: LineRoute = _main_route()
	var first: int = route.departures[0]
	check_equal(route.next_departure(first - 3.0), first, "Nächste Abfahrt")
	check_equal(route.next_departure(first + 0.5), route.departures[1], "Übernächste Abfahrt")
	check_equal(route.next_departure(1439.0), first, "Nach Betriebsschluss die erste Fahrt")
	check_equal(Timetable.clock_text(1445.0), "00:05", "Uhrzeit nach Mitternacht")


func test_route_finds_places_along_its_path() -> void:
	var route: LineRoute = _main_route()
	for distance: float in [80.0, 700.0, 2500.0] as Array[float]:
		var point: Vector3 = route.point_at(distance)
		var found: float = route.locate(Vector2(point.x, point.z), distance - 40.0, distance + 60.0)
		check_near(found, distance, 0.6, "Strecke bei %.0f m" % distance)
	var trip: Trip = Trip.create(route, 600)
	for index: int in range(1, route.stops.size()):
		var planned: float = trip.planned_at(route.stops[index].distance)
		check_near(planned, trip.planned(index) - Trip.DWELL, 0.05, "Ankunft %s" % route.stops[index].name)
	check(trip.planned_at(route.stops[1].distance - 200.0) < trip.planned(1), "Unterwegs früher als am Halt")


func test_demand_follows_the_day() -> void:
	check(Demand.rush(7.3) > 1.8, "Andrang am Morgen %.2f" % Demand.rush(7.3))
	check(Demand.rush(7.3) > Demand.rush(10.0) and Demand.rush(10.0) > Demand.rush(22.5), "Tagesgang")
	var weather: Weather = Weather.create(Weather.Kind.CLEAR)
	var morning: Demand = Demand.create(Trip.create(_main_route(), 7 * 60 + 7), 41, 58, weather)
	var night: Demand = Demand.create(Trip.create(_main_route(), 22 * 60 + 7), 41, 58, weather)
	check(morning.riders.size() > night.riders.size(), "Morgens voller: %d statt %d" % [
		morning.riders.size(), night.riders.size()
	])
	var again: Demand = Demand.create(Trip.create(_main_route(), 7 * 60 + 7), 41, 58, weather)
	check_equal(again.riders.size(), morning.riders.size(), "Gleicher Startwert, gleiche Fahrgäste")
	for rider: Rider in morning.riders:
		check(rider.to > rider.from, "Ziel hinter dem Einstieg")
	var waiting: Array[Rider] = morning.waiting_at(0)
	if not waiting.is_empty():
		waiting[0].state = Rider.State.RIDING
		check_equal(morning.waiting_at(0).size(), waiting.size() - 1, "Eingestiegen wartet nicht mehr")
