extends WorldCase
## Fährt mit dem Autopiloten über die Straßen der echten Welt.

const _DRIVE_SECONDS: float = 75.0
const _GOAL: Vector2 = Vector2(-2404.0, 511.0)


func test_every_bus_follows_the_road() -> void:
	for type: BusSpec in BusSpec.types():
		await _setup(type.id, GameSession.find_start("Im Sässel", "Mayen"))
		var bus: Bus = _drive.bus
		var heading: Vector3 = -bus.sections[0].global_basis.z
		var path: PackedVector3Array = RouteFinder.new(_fixture.index).find(
			Vector2(bus.focus().x, bus.focus().z), Vector2(heading.x, heading.z), _GOAL
		)
		check(path.size() > 1000, "Weg nach Ochtendung gefunden (%d Punkte)" % path.size())
		_fixture.survey(path, _DRIVE_SECONDS * 14.0)
		var pilot: Autopilot = Autopilot.new(bus, path)
		pilot.target_speed = 12.0
		var off_road: PackedStringArray = []
		var roll: float = 0.0
		var touched: String = ""
		for _step: int in roundi(_DRIVE_SECONDS * 10.0):
			pilot.steer()
			await _seconds(0.1)
			for section: BusSection in bus.sections:
				roll = maxf(roll, rad_to_deg(absf(asin(section.global_basis.x.y))))
			off_road.append_array(_wheels_off_road())
			if touched.is_empty():
				touched = _collision_place()
		var label: String = bus.spec.display_name
		check(bus.odometer > 500.0, "%s: %.0f m gefahren" % [label, bus.odometer])
		check(pilot.worst_offset < 1.2, "%s: %.2f m neben der Linie" % [label, pilot.worst_offset])
		check(off_road.is_empty(), "%s: Räder neben der Fahrbahn bei %s" % [label, ", ".join(off_road)])
		check(touched.is_empty(), "%s: berührt %s" % [label, touched])
		check(roll < 7.0, "%s: Seitenneigung %.1f°" % [label, roll])
		_drive.free()


## Der Bus ist schneller als das Nachladen: Statt ins Leere zu fallen, wartet er auf festen Boden und
## fährt dann mit seinem alten Tempo weiter.
func test_the_bus_waits_for_missing_ground() -> void:
	await _setup(BusSpec.Id.SOLO, GameSession.find_start("Im Sässel", "Mayen"))
	var bus: Bus = _drive.bus
	var begin: GameSession.StartPoint = GameSession.current_start()
	var path: PackedVector3Array = begin.route.path.slice(begin.route.index_at(begin.stop.distance) - 4)
	_drive._collision.set_process(false)
	var pilot: Autopilot = Autopilot.new(bus, path)
	pilot.target_speed = 14.0
	var seconds: float = 0.0
	var speed: float = 0.0
	while not bus.is_frozen() and seconds < 60.0:
		speed = bus.speed
		pilot.steer()
		await _seconds(0.1)
		seconds += 0.1
	check(bus.is_frozen(), "Bus wartet nach %.0f m auf festen Boden" % bus.odometer)
	check(speed > 2.0, "Er war mit %.0f km/h unterwegs" % (speed * 3.6))
	var place: Vector3 = bus.focus()
	var spot: RoadSpot = _fixture.index.road_spot(Vector2(place.x, place.z), 20.0)
	check_near(place.y, spot.geometry.sample(spot.distance, spot.offset).y, 0.4, "Bus steht noch auf der Straße")
	await check_eventually(_drive.is_ready_to_drive, 20.0, "Boden nachgeladen")
	await _seconds(0.1)
	check_near(bus.speed, speed, 0.6, "Weiter mit dem alten Tempo")
	_drive.free()


## Die engsten Kehren aller Linien führen um die Spitzen dreier Verkehrsinseln: zweimal in Bassenheim
## und an der Auffahrt zur Autobahn. Auch dort bleibt jeder Wagen auf der Fahrbahn.
func test_articulated_buses_turn_around_the_islands() -> void:
	for which: BusSpec.Id in [BusSpec.Id.ARTICULATED, BusSpec.Id.DOUBLE_ARTICULATED] as Array[BusSpec.Id]:
		await _setup(which, GameSession.find_start("Im Sässel", "Mayen"))
		await _turn("350", "Mayen", Vector2(2536.0, -693.0))
		await _turn("301", "Neuwied", Vector2(3434.0, -656.0))
		await _turn("331", "Bubenheim", Vector2(2657.0, -566.0))
		_drive.free()


## Fährt eine Linie nur rund um [param place] ab.
func _turn(line: String, destination: String, place: Vector2) -> void:
	const AROUND: float = 45.0
	const LONGEST: float = 70.0
	var route: LineRoute = null
	for candidate: LineRoute in LineNetwork.shared().directions(line):
		if candidate.destination.begins_with(destination):
			route = candidate
	var middle: float = route.locate(place, 0.0, route.length())
	var first: int = route.index_at(middle - AROUND)
	var path: PackedVector3Array = route.path.slice(first, route.index_at(middle + AROUND))
	_fixture.survey(path, INF)
	var bus: Bus = _drive.bus
	_drive._move_to(BusPlacement.anchors_at(
		_fixture.index, bus.anchor_stations(), path[0], route.heading_at(route.distances[first])
	))
	await _wait_for_ground()
	var pilot: Autopilot = Autopilot.new(bus, path)
	pilot.target_speed = 7.0
	var off_road: PackedStringArray = []
	var touched: String = ""
	var seconds: float = 0.0
	while pilot.progress < path.size() - 4 and seconds < LONGEST:
		pilot.steer()
		await _seconds(0.1)
		seconds += 0.1
		off_road.append_array(_wheels_off_road())
		if touched.is_empty():
			touched = _collision_place()
	var label: String = "%s, Linie %s" % [bus.spec.display_name, line]
	check(seconds < LONGEST, "%s: in %.0f s um die Insel" % [label, seconds])
	check(off_road.is_empty(), "%s: Räder neben der Fahrbahn bei %s" % [label, ", ".join(off_road)])
	check(touched.is_empty(), "%s: berührt %s" % [label, touched])
