extends TestCase
## Fahrgastraum: Plätze und Wege in jedem Bus, Gedränge im Berufsverkehr und Rücksicht im Gang.

const _MILD: float = 14.0
const _VARIETY: int = 40


func test_every_seat_can_be_reached() -> void:
	const NARROWEST: float = 0.5
	for key: int in BusSpec.KEYS.size():
		var spec: BusSpec = BusSpec.create(key as BusSpec.Id)
		var map: CabinMap = CabinMap.create(spec)
		var rig: PersonRig = PersonRig.create(PersonShape.create(5, _MILD))
		check(map.free_seats() >= 22, "%s: %d Sitze" % [spec.title(), map.free_seats()])
		check_equal(map.places.any(func(place: CabinMap.Place) -> bool: return not place.is_seat), not map.is_coach(),
			"%s: Stehplätze" % spec.title())
		for place: CabinMap.Place in map.places:
			var ways: Array[CabinMap.Stretch] = map.way_to_place(place, rig)
			check_equal(ways[0].section, 0, "Weg beginnt vorn")
			check_equal(ways[-1].section, place.section, "Weg endet im richtigen Wagenteil")
			for number: int in ways.size():
				check(number == 0 or absi(ways[number].section - ways[number - 1].section) == 1, "Wagenteile der Reihe nach")
				for point: Vector3 in ways[number].points:
					check(absf(point.x) < NARROWEST, "%s: Weg im Gang (%.2f m)" % [spec.title(), point.x])
			check(map.aisle_point(place, rig).distance_to(ways[-1].points[-1]) < 0.01, "Weg endet am Platz")
		for door: int in spec.doors.size():
			var out: Array[CabinMap.Stretch] = map.way_to_door(spec.segments.size() - 1, spec.length - 2.0, door)
			check_equal(out[-1].section, map.section_of(spec.doors[door].station), "Weg endet an der Tür")


## Beim Aussteigen muss niemand über einen Sitznachbarn steigen, der noch weiterfährt.
func test_nobody_is_boxed_in() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 12
	var map: CabinMap = CabinMap.create(BusSpec.create(BusSpec.Id.SOLO))
	var seated: int = 0
	for number: int in 60:
		var rider: Rider = Rider.new()
		rider.number = number
		rider.to = random.randi_range(1, 9)
		var place: CabinMap.Place = map.find_place(rider, PersonShape.create(number, _MILD), random)
		if place == null:
			continue
		check(place.rider == null, "Platz %d war frei" % number)
		place.rider = rider
		seated += 1
	check(seated >= 24, "%d Fahrgäste untergebracht" % seated)
	for place: CabinMap.Place in map.places:
		if place.rider != null and place.beside != null and place.beside.rider != null:
			check(place.beside.rider.to <= place.rider.to, "Am Gang steigt zuerst aus")


## Nachbarplätze kennen einander; trotzdem bleibt nach einer Fahrt keiner im Speicher zurück.
func test_places_are_freed_with_their_map() -> void:
	for spec: BusSpec in BusSpec.all():
		var traces: Array[WeakRef] = _trace_places(spec)
		check(traces.size() > 20, "%s: %d Plätze" % [spec.title(), traces.size()])
		var left: int = traces.filter(func(trace: WeakRef) -> bool: return trace.get_ref() != null).size()
		check_equal(left, 0, "%s: übrige Plätze" % spec.title())


## Schwache Verweise auf alle Plätze einer Karte, die beim Verlassen dieser Funktion vergeht.
static func _trace_places(spec: BusSpec) -> Array[WeakRef]:
	var traces: Array[WeakRef] = []
	for place: CabinMap.Place in CabinMap.create(spec).places:
		traces.append(weakref(place))
	return traces


## Stehende haben Abstand voneinander, von den Sitzen und von den Türen.
func test_standing_people_have_room() -> void:
	const CLOSEST: float = 0.34
	const FEWEST: PackedInt32Array = [20, 22, 28]
	for spec: BusSpec in BusSpec.all():
		if spec.standing == 0:
			continue
		var stands: Array[CabinMap.Place] = CabinMap.create(spec).places.filter(
			func(place: CabinMap.Place) -> bool: return not place.is_seat
		)
		check(stands.size() >= FEWEST[spec.type], "%s: %d Stehplätze" % [spec.title(), stands.size()])
		var least: float = INF
		for first: int in stands.size():
			for second: int in range(first + 1, stands.size()):
				if stands[first].section == stands[second].section:
					least = minf(least, stands[first].point.distance_to(stands[second].point))
			for door: BusSpec.Door in spec.doors:
				var place: Vector3 = stands[first].point
				var is_clear: bool = place.x < 0.2 or absf(place.z - door.station) > door.width * 0.5
				check(is_clear, "%s: Stehplatz bei %.1f m verstellt keine Tür" % [spec.title(), place.z])
		check(least >= CLOSEST, "%s: engster Abstand %.2f m" % [spec.title(), least])


## Auf keiner Abfahrt des Fahrplans muss jemand stehen bleiben, gleich mit welchem Bus. Bei
## Starkregen fahren mehr Menschen mit; dann darf es ausnahmsweise eng werden.
func test_no_departure_leaves_people_behind() -> void:
	const RARELY: float = 0.004
	var shapes: Array[PersonShape] = []
	for number: int in _VARIETY:
		shapes.append(PersonShape.create(number, _MILD))
	for kind: Weather.Kind in [Weather.Kind.CLEAR, Weather.Kind.DOWNPOUR] as Array[Weather.Kind]:
		for key: int in BusSpec.KEYS.size():
			var map: CabinMap = CabinMap.create(BusSpec.create(key as BusSpec.Id))
			var counts: Vector2i = Vector2i.ZERO
			for route: LineRoute in LineNetwork.shared().routes:
				for departure: int in route.departures:
					var demand: Demand = Demand.create(
						Trip.create(route, departure), map.spec.seats, map.places.size(), Weather.create(kind)
					)
					counts += _ride(map, route, demand, shapes)
			var allowed: int = floori(counts.x * RARELY) if kind == Weather.Kind.DOWNPOUR else 0
			check(counts.x > 2500, "%s: %d Fahrgäste am Tag" % [map.spec.title(), counts.x])
			check(counts.y <= allowed, "%s: %d von %d finden keinen Platz" % [map.spec.title(), counts.y, counts.x])


## Fährt eine Fahrt in Gedanken ab. Ergebnis: Fahrgäste und wie viele davon keinen Platz fanden.
func _ride(map: CabinMap, route: LineRoute, demand: Demand, shapes: Array[PersonShape]) -> Vector2i:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 71
	var refused: int = 0
	for place: CabinMap.Place in map.places:
		place.rider = null
	for stop: int in range(Rider.ABOARD, route.stops.size()):
		for place: CabinMap.Place in map.places:
			if place.rider != null and place.rider.to == stop:
				place.rider = null
		for rider: Rider in demand.riders:
			if rider.from == stop:
				var place: CabinMap.Place = map.find_place(rider, shapes[rider.number % _VARIETY], random)
				if place == null:
					refused += 1
				else:
					place.rider = rider
	return Vector2i(demand.riders.size(), refused)


## Wer durch den Gang geht und wer dort steht, treten beide zur Seite statt durcheinander hindurch.
func test_people_squeeze_past_each_other() -> void:
	const STEP: float = 0.02
	const SHOULDERS: float = 0.4
	var bus: Bus = Bus.create(BusSpec.Id.SOLO)
	var outside: Node3D = Node3D.new()
	add_child(bus)
	add_child(outside)
	var cabin: Cabin = Cabin.create(bus, outside)
	var standing: Passenger = _create_passenger(cabin, 4)
	standing.start_riding(_find(cabin.map, func(place: CabinMap.Place) -> bool:
		return not place.is_seat and absf(place.point.x) < 0.2 and place.point.z > 4.0
	))
	var walking: Passenger = _create_passenger(cabin, 9)
	cabin.put(walking.person, 0, cabin.map.pay_point(), CabinMap.pay_yaw())
	walking.reserve(_find(cabin.map, func(place: CabinMap.Place) -> bool: return place.is_seat and place.point.z > 9.0))
	walking.go_to_place()
	var everyone: Array[Passenger] = [standing, walking]
	var closest: float = INF
	var elapsed: float = 0.0
	while walking.stage == Passenger.Stage.GOING_IN and elapsed < 40.0:
		var walkers: Array[Passenger] = AisleManners.walkers_in(everyone)
		for passenger: Passenger in everyone:
			passenger.give_way(AisleManners.is_blocked(passenger, everyone), STEP)
			passenger.update(STEP)
			passenger.step_aside(AisleManners.sidestep(passenger, everyone, walkers), STEP)
		var away: Vector3 = walking.person.position - standing.person.position
		if absf(away.z) < 0.15:
			closest = minf(closest, absf(away.x + walking.person.sidestep - standing.person.sidestep))
		elapsed += STEP
	check(elapsed < 30.0, "Platz nach %.0f s erreicht" % elapsed)
	check(closest >= SHOULDERS and closest < 1.0, "Mit %.2f m Abstand vorbei" % closest)
	bus.free()
	outside.free()


func _create_passenger(cabin: Cabin, number: int) -> Passenger:
	var rider: Rider = Rider.new()
	rider.number = number
	return Passenger.create(rider, PersonModel.build(number, _MILD), cabin)


func _find(map: CabinMap, condition: Callable) -> CabinMap.Place:
	return map.places[map.places.find_custom(condition)]
