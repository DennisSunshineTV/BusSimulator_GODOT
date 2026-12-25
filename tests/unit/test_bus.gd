extends TestCase
## Prüft Bustypen, Sitzplan, Modelle und Bordausrüstung ohne Fahrt.

const _STEP: float = 0.05


func _pass_time(equipment: BusEquipment, seconds: float, speed_kmh: float, steer: float) -> void:
	for _step: int in roundi(seconds / _STEP):
		equipment.update(_STEP, speed_kmh, steer)


func test_buses_with_plausible_data() -> void:
	var specs: Array[BusSpec] = BusSpec.all()
	check_equal(specs.size(), 7, "Anzahl der Busse")
	check_equal(BusSpec.types().size(), 4, "Anzahl der Bustypen")
	for index: int in specs.size():
		var spec: BusSpec = specs[index]
		check_equal(int(spec.id), index, "%s: Reihenfolge" % spec.title())
		check_equal(BusSpec.id_of(spec.key), index, "%s: Kennung" % spec.title())
		check_near(
			spec.segments[-1].back, spec.length, 0.01, "%s: Länge der Wagenteile" % spec.title()
		)
	check_equal(specs[BusSpec.Id.SOLO].segments.size(), 1, "Normalbus ohne Gelenk")
	check_equal(specs[BusSpec.Id.ARTICULATED].segments.size(), 2, "Gelenkbus mit einem Gelenk")
	check_equal(specs[BusSpec.Id.DOUBLE_ARTICULATED].segments.size(), 3, "Doppelgelenkbus")
	check_equal(specs[BusSpec.Id.COACH].segments.size(), 1, "Reisebus ohne Gelenk")
	check_equal(BusSpec.id_of("unbekannt"), -1, "Unbekannte Kennung")


## Normal-, Gelenk- und Doppelgelenkbus gibt es auch ohne die hinterste Tür.
func test_versions_without_the_rear_door() -> void:
	const DOORS: Dictionary[BusSpec.Id, Vector2i] = {
		BusSpec.Id.SOLO: Vector2i(3, 2),
		BusSpec.Id.ARTICULATED: Vector2i(4, 3),
		BusSpec.Id.DOUBLE_ARTICULATED: Vector2i(5, 4),
	}
	check_equal(BusSpec.versions_of(BusSpec.Id.COACH).size(), 1, "Reisebus in einer Ausführung")
	for type: BusSpec.Id in DOORS:
		var versions: Array[BusSpec] = BusSpec.versions_of(type)
		check_equal(versions.size(), 2, "Zwei Ausführungen")
		var full: BusSpec = versions[0]
		var short: BusSpec = versions[1]
		check_equal(Vector2i(full.doors.size(), short.doors.size()), DOORS[type], "%s: Türen" % full.display_name)
		for index: int in short.doors.size():
			check_equal(short.doors[index].station, full.doors[index].station, "%s: Tür %d bleibt" % [short.title(), index + 1])
		check(short.seats > full.seats, "%s: Sitze statt der Tür" % short.title())
		check(short.total_mass() < full.total_mass(), "%s: etwas leichter" % short.title())
		check(short.title() != full.title() and short.display_name == full.display_name, "%s: Name" % short.title())
		var gap: float = full.doors[-1].station
		check(
			SeatPlan.create(short).seats.any(func(seat: SeatPlan.Seat) -> bool:
				return seat.place.x > 0.5 and absf(seat.place.z - gap) < 0.8),
			"%s: Sitz an der Stelle der Tür" % short.title()
		)


func test_seats_match_data_sheet_and_do_not_overlap() -> void:
	for spec: BusSpec in BusSpec.all():
		var seats: Array[SeatPlan.Seat] = SeatPlan.create(spec).seats
		check_equal(seats.size(), spec.seats, "%s: Sitzplätze" % spec.title())
		var narrowest: float = INF
		for index: int in seats.size():
			var place: Vector3 = seats[index].place
			check(absf(place.x) < BusSpec.WIDTH * 0.5 - 0.2, "%s: Sitz im Bus" % spec.title())
			for other: int in index:
				narrowest = minf(narrowest, place.distance_to(seats[other].place))
		check(narrowest > 0.42, "%s: Sitzabstand %.2f m" % [spec.title(), narrowest])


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
		_check_wheels_turn_freely(sheet)
		_check_seats_stay_out_of_wheel_wells(sheet)
		_check_aisle_is_clear(sheet)
		var model: BusModel = BusModel.create(sheet)
		add_child(model)
		var spec: BusSpec = model.spec
		check_equal(model.bodies.size(), spec.segments.size(), "%s: Wagenteile" % spec.title())
		check_equal(model.doors.size(), spec.doors.size(), "%s: Türen" % spec.title())
		check_equal(model.mirrors.size(), 3, "%s: Spiegel" % spec.title())
		var bounds: AABB = _bounds(model)
		check_near(bounds.size.z, spec.length, 0.9, "%s: Länge des Modells" % spec.title())
		check(bounds.position.y > -0.05, "%s: nichts unter der Fahrbahn" % spec.title())
		check(bounds.end.y < 4.0, "%s: Höhe %.2f m" % [spec.title(), bounds.end.y])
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
	check(worst < 0.01, "%s: %.1f %% gewendete Flächen (%s)" % [sheet.spec.title(), worst * 100.0, where])


## Über dem Gang liegt zwischen Boden und Kniehöhe nichts, das von außen hereinragt.
func _check_aisle_is_clear(sheet: BusModel.Blueprint) -> void:
	for section: int in sheet.plans.size():
		var span: AABB = AABB(
			Vector3(-0.2, sheet.spec.floor_height + 0.02, sheet.plans[section].z(sheet.plans[section].segment.front + 1.2)),
			Vector3(0.4, 0.5, sheet.plans[section].segment.back - sheet.plans[section].segment.front - 2.4)
		)
		for material: StringName in sheet.exteriors[section].surface_ids():
			var surface: SurfaceBuilder = sheet.exteriors[section].on(material)
			for corner: int in range(0, surface.indices.size(), 3):
				var box: AABB = AABB(surface.vertices[surface.indices[corner]], Vector3.ZERO)
				box = box.expand(surface.vertices[surface.indices[corner + 1]]).expand(surface.vertices[surface.indices[corner + 2]])
				if span.intersects(box.grow(0.001)):
					check(false, "%s: %s im Gang bei %s" % [sheet.spec.title(), material, box.get_center().snappedf(0.01)])
					return


## Kein Sitz ragt durch die Wände in ein Radhaus.
func _check_seats_stay_out_of_wheel_wells(sheet: BusModel.Blueprint) -> void:
	var radius: float = sheet.spec.wheel_radius + BodyPlan.ARCH_GAP
	for section: int in sheet.plans.size():
		for axle: BusSpec.Axle in sheet.plans[section].segment.axles:
			var inside: int = 0
			for seat: SeatPlan.Seat in sheet.seats.in_section(section):
				if absf(seat.place.z - axle.station) > 1.2:
					continue
				var parts: PartSet = sheet.seat_parts[1 if seat.is_aisle else 0]
				for material: StringName in parts.surface_ids():
					for vertex: Vector3 in parts.on(material).vertices:
						var spot: Vector3 = seat.place + vertex
						var from_hub: Vector2 = Vector2(spot.z - axle.station, maxf(spot.y - sheet.spec.wheel_radius, 0.0))
						inside += 1 if absf(spot.x) > BodyMesher.WHEEL_WELL and from_hub.length() < radius else 0
			check_equal(inside, 0, "%s: Sitzteile im Radhaus an Station %.2f" % [sheet.spec.title(), axle.station])


## Auch voll eingeschlagen stößt kein Rad an Radkasten, Boden oder Einbauten.
func _check_wheels_turn_freely(sheet: BusModel.Blueprint) -> void:
	var steering: BusSteering = BusSteering.new(sheet.spec)
	for section: int in sheet.plans.size():
		var plan: BodyPlan = sheet.plans[section]
		var sets: Array[PartSet] = [sheet.exteriors[section], sheet.interiors[0 if section == 0 else section + 1]]
		if section == 0:
			sets.append(sheet.interiors[1])
		for axle: BusSpec.Axle in plan.segment.axles:
			if not axle.steered and axle.follow_ratio == 0.0:
				continue
			for direction: float in [-1.0, 1.0] as Array[float]:
				var mount: Vector3 = Vector3(BusModel.wheel_offset(), sheet.spec.wheel_radius, plan.z(axle.station))
				steering.angle = steering.limit_at(0.0) * direction
				var turn: float = Bus.MAX_JOINT_YAW * axle.follow_ratio * direction
				if axle.steered:
					turn = steering.angle_for(axle, sheet.spec.track * 0.5, 0.0)
				var where: String = _first_touch(sets, Transform3D(Basis(Vector3.UP, -turn), mount), sheet.spec.wheel_radius)
				check(where.is_empty(), "%s: Rad bei %.0f° an Station %.2f stößt an %s" % [
					sheet.spec.title(), rad_to_deg(turn), axle.station, where
				])


## Baustoff des ersten Bauteils, das in den Reifen ragt. Der Reifen wird mit Strecken abgetastet.
func _first_touch(sets: Array[PartSet], wheel: Transform3D, radius: float) -> String:
	const SPOKES: int = 24
	const SPARE: float = 0.012
	var half: float = WheelMesher.TIRE_WIDTH * 0.5 - SPARE
	var lines: PackedVector3Array = []
	for spoke: int in SPOKES:
		var out: Vector3 = Vector3(0.0, sin(TAU * spoke / SPOKES), cos(TAU * spoke / SPOKES))
		for side: float in [-half, half] as Array[float]:
			lines.append(wheel * (out * radius * 0.7 + Vector3.RIGHT * side))
			lines.append(wheel * (out * (radius - SPARE * 3.0) + Vector3.RIGHT * side))
		lines.append(wheel * (out * (radius - SPARE) + Vector3.LEFT * half * 0.7))
		lines.append(wheel * (out * (radius - SPARE) + Vector3.RIGHT * half * 0.7))
	var around: AABB = AABB(wheel.origin, Vector3.ZERO).grow(radius)
	for parts: PartSet in sets:
		for material: StringName in parts.surface_ids():
			var surface: SurfaceBuilder = parts.on(material)
			for corner: int in range(0, surface.indices.size(), 3):
				var a: Vector3 = surface.vertices[surface.indices[corner]]
				var b: Vector3 = surface.vertices[surface.indices[corner + 1]]
				var c: Vector3 = surface.vertices[surface.indices[corner + 2]]
				if not around.intersects(AABB(a, Vector3.ZERO).expand(b).expand(c).grow(0.001)):
					continue
				for line: int in range(0, lines.size(), 2):
					if Geometry3D.segment_intersects_triangle(lines[line], lines[line + 1], a, b, c) != null:
						return "%s bei %s" % [material, ((a + b + c) / 3.0 - wheel.origin).snappedf(0.01)]
	return ""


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
		check(used > 1.0 and used < 12.0, "%s: %.1f kWh in 30 s Volllast" % [spec.title(), used])
		var before: float = train.energy
		for _step: int in 200:
			train.update(0.0, speed, 0.0, false, _STEP)
		check_equal(train.energy > before, train.is_electric(), "%s: Rückgewinnung" % spec.title())


func test_doors_only_open_at_standstill() -> void:
	for spec: BusSpec in BusSpec.all():
		var equipment: BusEquipment = BusEquipment.new(spec)
		var notices: PackedStringArray = []
		equipment.notice.connect(func(text: String) -> void: notices.append(text))
		equipment.toggle_all_doors(30.0)
		check(equipment.are_doors_closed(), "%s: verriegelt in Fahrt" % spec.title())
		check(notices.size() > 0, "%s: Hinweis für den Fahrer" % spec.title())
		equipment.toggle_all_doors(0.0)
		check(not equipment.are_doors_closed(), "%s: gelten sofort als offen" % spec.title())
		_pass_time(equipment, 0.5, 0.0, 0.0)
		check(
			equipment.door_opening[0] > 0.05 and equipment.door_opening[0] < 0.6,
			"%s: Tür bewegt sich allmählich" % spec.title()
		)
		_pass_time(equipment, 4.0, 0.0, 0.0)
		for opening: float in equipment.door_opening:
			check_near(opening, 1.0, 0.001, "%s: ganz offen" % spec.title())
		equipment.toggle_door(0, 0.0)
		_pass_time(equipment, 4.0, 0.0, 0.0)
		check_near(equipment.door_opening[0], 0.0, 0.001, "%s: Tür 1 zu" % spec.title())
		check(not equipment.are_doors_closed(), "%s: übrige Türen offen" % spec.title())
		equipment.toggle_all_doors(0.0)
		_pass_time(equipment, 4.0, 0.0, 0.0)
		check(equipment.are_doors_closed(), "%s: alle zu" % spec.title())
		equipment.toggle_door(99, 0.0)
		check(equipment.are_doors_closed(), "%s: fehlende Tür ohne Wirkung" % spec.title())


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
