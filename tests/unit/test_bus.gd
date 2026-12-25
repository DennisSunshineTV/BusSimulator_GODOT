extends TestCase
## Prüft Bustypen, Sitzplan, Modelle und Bordausrüstung ohne Fahrt.

const _STEP: float = 0.05


func _pass_time(equipment: BusEquipment, seconds: float, speed_kmh: float, steer: float) -> void:
	for _step: int in roundi(seconds / _STEP):
		equipment.update(_STEP, speed_kmh, steer)


func test_four_buses_with_plausible_data() -> void:
	var specs: Array[BusSpec] = BusSpec.all()
	check_equal(specs.size(), 4, "Anzahl der Busse")
	for index: int in specs.size():
		var spec: BusSpec = specs[index]
		check_equal(int(spec.id), index, "%s: Reihenfolge" % spec.display_name)
		check_equal(BusSpec.id_of(spec.key), index, "%s: Kennung" % spec.display_name)
		check_near(
			spec.segments[-1].back, spec.length, 0.01, "%s: Länge der Wagenteile" % spec.display_name
		)
	check_equal(specs[BusSpec.Id.SOLO].segments.size(), 1, "Normalbus ohne Gelenk")
	check_equal(specs[BusSpec.Id.ARTICULATED].segments.size(), 2, "Gelenkbus mit einem Gelenk")
	check_equal(specs[BusSpec.Id.DOUBLE_ARTICULATED].segments.size(), 3, "Doppelgelenkbus")
	check_equal(specs[BusSpec.Id.COACH].segments.size(), 1, "Reisebus ohne Gelenk")
	check_equal(BusSpec.id_of("unbekannt"), -1, "Unbekannte Kennung")


func test_seats_match_data_sheet_and_do_not_overlap() -> void:
	for spec: BusSpec in BusSpec.all():
		var seats: Array[SeatPlan.Seat] = SeatPlan.create(spec).seats
		check_equal(seats.size(), spec.seats, "%s: Sitzplätze" % spec.display_name)
		var narrowest: float = INF
		for index: int in seats.size():
			var place: Vector3 = seats[index].place
			check(absf(place.x) < BusSpec.WIDTH * 0.5 - 0.2, "%s: Sitz im Bus" % spec.display_name)
			for other: int in index:
				narrowest = minf(narrowest, place.distance_to(seats[other].place))
		check(narrowest > 0.42, "%s: Sitzabstand %.2f m" % [spec.display_name, narrowest])


func test_models_are_complete() -> void:
	var sheets: Array[BusModel.Blueprint] = []
	sheets.resize(BusSpec.KEYS.size())
	for which: int in sheets.size():
		Jobs.submit(
			BusModel.draft.bind(which as BusSpec.Id),
			func(sheet: BusModel.Blueprint) -> void: sheets[which] = sheet
		)
	await check_eventually(func() -> bool: return not (null in sheets), 30.0, "Modelle berechnet")
	for sheet: BusModel.Blueprint in sheets:
		if sheet == null:
			continue
		_check_facing(sheet)
		var model: BusModel = BusModel.create(sheet)
		add_child(model)
		var spec: BusSpec = model.spec
		check_equal(model.bodies.size(), spec.segments.size(), "%s: Wagenteile" % spec.display_name)
		check_equal(model.doors.size(), spec.doors.size(), "%s: Türen" % spec.display_name)
		check_equal(model.mirrors.size(), 3, "%s: Spiegel" % spec.display_name)
		var bounds: AABB = _bounds(model)
		check_near(bounds.size.z, spec.length, 0.9, "%s: Länge des Modells" % spec.display_name)
		check(bounds.position.y > -0.05, "%s: nichts unter der Fahrbahn" % spec.display_name)
		check(bounds.end.y < 4.0, "%s: Höhe %.2f m" % [spec.display_name, bounds.end.y])
		model.free()


## Kein Bauteil darf nach innen gewendet sein; einzelne entartete Dreiecke an Polen zählen nicht.
func _check_facing(sheet: BusModel.Blueprint) -> void:
	var sets: Array[PartSet] = [sheet.steering_wheel, sheet.single_wheel, sheet.twin_wheel]
	sets.append_array(sheet.exteriors)
	sets.append_array(sheet.interiors)
	sets.append_array(sheet.seat_parts)
	for door: BusDoor.Draft in sheet.doors:
		sets.append_array(door.leaves)
	var worst: float = 0.0
	var where: String = ""
	for number: int in sets.size():
		for material: StringName in sets[number].surface_ids():
			var share: float = MeshCheck.flipped_share(sets[number].on(material))
			if share > worst:
				worst = share
				where = "Bauteil %d, %s" % [number, material]
	check(worst < 0.01, "%s: %.1f %% gewendete Flächen (%s)" % [sheet.spec.display_name, worst * 100.0, where])


func _bounds(root: Node3D) -> AABB:
	var result: AABB = AABB()
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node
		if part.mesh == null:
			continue
		var box: AABB = part.global_transform * part.get_aabb()
		result = box if result.size == Vector3.ZERO else result.merge(box)
	return result


func test_driving_uses_energy_and_braking_recovers_it() -> void:
	for spec: BusSpec in BusSpec.all():
		var train: Powertrain = Powertrain.new(spec)
		train.selector = Powertrain.Selector.DRIVE
		var speed: float = 12.0 / spec.wheel_radius
		var full: float = train.energy
		for _step: int in 600:
			train.update(1.0, speed, 0.0, false, _STEP)
		var used: float = (full - train.energy) * spec.energy_kwh
		check(used > 1.0 and used < 12.0, "%s: %.1f kWh in 30 s Volllast" % [spec.display_name, used])
		var before: float = train.energy
		for _step: int in 200:
			train.update(0.0, speed, 0.0, false, _STEP)
		check_equal(train.energy > before, train.is_electric(), "%s: Rückgewinnung" % spec.display_name)


func test_doors_only_open_at_standstill() -> void:
	for spec: BusSpec in BusSpec.all():
		var equipment: BusEquipment = BusEquipment.new(spec)
		var notices: PackedStringArray = []
		equipment.notice.connect(func(text: String) -> void: notices.append(text))
		equipment.toggle_all_doors(30.0)
		check(equipment.are_doors_closed(), "%s: verriegelt in Fahrt" % spec.display_name)
		check(notices.size() > 0, "%s: Hinweis für den Fahrer" % spec.display_name)
		equipment.toggle_all_doors(0.0)
		check(not equipment.are_doors_closed(), "%s: gelten sofort als offen" % spec.display_name)
		_pass_time(equipment, 0.5, 0.0, 0.0)
		check(
			equipment.door_opening[0] > 0.05 and equipment.door_opening[0] < 0.6,
			"%s: Tür bewegt sich allmählich" % spec.display_name
		)
		_pass_time(equipment, 4.0, 0.0, 0.0)
		for opening: float in equipment.door_opening:
			check_near(opening, 1.0, 0.001, "%s: ganz offen" % spec.display_name)
		equipment.toggle_door(0, 0.0)
		_pass_time(equipment, 4.0, 0.0, 0.0)
		check_near(equipment.door_opening[0], 0.0, 0.001, "%s: Tür 1 zu" % spec.display_name)
		check(not equipment.are_doors_closed(), "%s: übrige Türen offen" % spec.display_name)
		equipment.toggle_all_doors(0.0)
		_pass_time(equipment, 4.0, 0.0, 0.0)
		check(equipment.are_doors_closed(), "%s: alle zu" % spec.display_name)
		equipment.toggle_door(99, 0.0)
		check(equipment.are_doors_closed(), "%s: fehlende Tür ohne Wirkung" % spec.display_name)


func test_indicator_cancels_after_the_turn() -> void:
	var equipment: BusEquipment = BusEquipment.new(BusSpec.create(BusSpec.Id.SOLO))
	equipment.toggle_indicator(BusEquipment.Indicator.RIGHT)
	check(equipment.is_right_lit() and not equipment.is_left_lit(), "Rechts leuchtet")
	_pass_time(equipment, 3.0, 20.0, 0.0)
	check_equal(equipment.indicator, BusEquipment.Indicator.RIGHT, "Bleibt vor der Kurve an")
	_pass_time(equipment, 2.0, 20.0, 0.4)
	check_equal(equipment.indicator, BusEquipment.Indicator.RIGHT, "Bleibt in der Kurve an")
	_pass_time(equipment, 0.2, 20.0, 0.0)
	check_equal(equipment.indicator, BusEquipment.Indicator.OFF, "Geht nach der Kurve aus")
	equipment.toggle_indicator(BusEquipment.Indicator.HAZARD)
	check(equipment.is_right_lit() and equipment.is_left_lit(), "Warnblinker auf beiden Seiten")
	_pass_time(equipment, 2.0, 20.0, 0.4)
	_pass_time(equipment, 2.0, 20.0, 0.0)
	check_equal(equipment.indicator, BusEquipment.Indicator.HAZARD, "Warnblinker bleibt an")


func test_kneeling_ends_when_driving_off() -> void:
	var equipment: BusEquipment = BusEquipment.new(BusSpec.create(BusSpec.Id.SOLO))
	equipment.toggle_kneeling(20.0)
	check(not equipment.kneel_wanted, "Kein Absenken in Fahrt")
	equipment.toggle_kneeling(0.0)
	_pass_time(equipment, 3.0, 0.0, 0.0)
	check_near(equipment.kneel, 1.0, 0.001, "Abgesenkt")
	_pass_time(equipment, 3.0, 12.0, 0.0)
	check_near(equipment.kneel, 0.0, 0.001, "Beim Anfahren angehoben")


func test_session_takes_bus_and_start_from_command_line() -> void:
	var bus: BusSpec.Id = GameSession.bus
	var start: GameSession.StartPoint = GameSession.start
	GameSession.apply(LaunchOptions.parse(["--bus=doppelgelenk", "--start=saessel"]))
	check(GameSession.is_driving, "Fahrt gewünscht")
	check_equal(GameSession.bus, BusSpec.Id.DOUBLE_ARTICULATED, "Bus")
	check_equal(GameSession.current_start().stop.name, "Im Sässel", "Start")
	GameSession.apply(LaunchOptions.parse([]))
	check(not GameSession.is_driving, "Ohne Angabe keine Fahrt")
	GameSession.bus = bus
	GameSession.start = start
