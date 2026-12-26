extends WorldCase
## Stellt alle Busse an die Haltestellen der echten Welt und prüft ihren Stand.


## Jeder Bus prüft andere Haltestellen, damit zusammen viele an die Reihe kommen. An der ersten
## reicht der längste bis in die Kehre hinter ihm.
func test_every_bus_stands_clear_at_its_start() -> void:
	const EVERY: int = 30
	const HAIRPIN: String = "Flöcksmühle"
	var starts: Array[GameSession.StartPoint] = GameSession.start_points()
	var types: Array[BusSpec] = BusSpec.types()
	for turn: int in types.size():
		await _setup(types[turn].id, starts[turn])
		var bus: Bus = _drive.bus
		for number: int in range(turn, starts.size(), EVERY):
			GameSession.start = starts[number]
			if bus.spec.id == BusSpec.Id.DOUBLE_ARTICULATED and number == turn:
				GameSession.start = GameSession.find_start(HAIRPIN)
			_drive.move_to_start()
			await _wait_for_ground()
			var before: Vector3 = bus.focus()
			await _seconds(3.0)
			var label: String = "%s, %s" % [bus.spec.display_name, GameSession.current_start().title()]
			check(bus.focus().distance_to(before) < 0.25, "%s: bleibt stehen" % label)
			check(bus.speed < 0.02, "%s: in Ruhe" % label)
			var touched: String = _collision_place()
			check(touched.is_empty(), "%s: berührt %s" % [label, touched])
			var watch: RoadWatch = RoadWatch.create(bus, _fixture.index)
			watch.update(1.0)
			check(watch.limit >= 20 and not watch.street.is_empty(), "%s: Straße „%s“, %d km/h" % [
				label, watch.street, watch.limit
			])
			_check_door(GameSession.current_start(), label)
			for section: BusSection in bus.sections:
				check(section.global_basis.y.y > 0.99, "%s: %s steht aufrecht" % [label, section.name])
			var off_road: PackedStringArray = _wheels_off_road()
			check(off_road.is_empty(), "%s: Räder neben der Fahrbahn bei %s" % [label, ", ".join(off_road)])
		_drive.free()


## Die vordere Tür steht am Haltepunkt, dicht am Bordstein.
func _check_door(start: GameSession.StartPoint, label: String) -> void:
	var front: BusSection = _drive.bus.sections[0]
	var station: float = _drive.bus.spec.doors[0].station
	var door: Vector3 = front.global_transform * Vector3(BusSpec.WIDTH * 0.5, 0.0, front.local_z(station))
	var away: Vector2 = Vector2(start.stop.kerb.x - door.x, start.stop.kerb.z - door.z)
	check(away.length() < 0.7, "%s: Tür %.1f m vom Haltepunkt" % [label, away.length()])


func _people_aboard() -> int:
	return _drive.bus.find_children("*", "Person", true, false).size()


## Wer am Ende noch im Bus sitzt, verschwindet mit seiner Fahrt und bleibt nicht als Figur zurück.
func test_passengers_leave_with_their_trip() -> void:
	_fixture = await WorldFixture.shared(get_tree())
	GameSession.apply(LaunchOptions.parse(["--bus=gelenk", "--line=350", "--direction=koblenz"]))
	GameSession.departure = GameSession.route().next_departure(7 * 60)
	_drive = await _fixture.create_drive(self)
	await check_eventually(_drive.is_ready_to_drive, 40.0, "Fahrgäste und Kollision bereit")
	var riding: int = _people_aboard()
	check(riding > 0, "Es fahren schon %d Menschen mit" % riding)
	_drive.begin_trip(_drive.duty.trip)
	await check_eventually(_drive.is_ready_to_drive, 40.0, "Zweite Fahrt bereit")
	await _seconds(0.1)
	check_equal(_people_aboard(), riding, "Dieselbe Fahrt beginnt mit denselben Menschen")
	_drive.end_duty()
	await _seconds(0.1)
	check_equal(_people_aboard(), 0, "Ohne Dienst ist der Bus leer")
	for section: BusSection in _drive.bus.sections:
		check_near(section.mass, section.segment.mass, 1.0, "%s wiegt nur noch sich selbst" % section.name)
	check(true not in _drive.bus.equipment.door_blocked, "Keine Tür ist mehr blockiert")
	_drive.free()
	GameSession.departure = -1


func test_reset_returns_a_lost_bus_to_the_road() -> void:
	await _setup(BusSpec.Id.ARTICULATED, GameSession.find_start("Plaidter Straße"))
	var bus: Bus = _drive.bus
	for section: BusSection in bus.sections:
		section.global_position += Vector3(6.0, -30.0, 6.0)
	await _seconds(0.5)
	await _wait_for_ground()
	await _seconds(2.0)
	for section: BusSection in bus.sections:
		check(section.global_basis.y.y > 0.99, "%s steht aufrecht" % section.name)
		for wheel: BusWheel in section.wheels:
			check(wheel.is_on_road, "Rad von %s auf der Fahrbahn" % section.name)
	_drive.free()
