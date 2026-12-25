extends DriveCase
## Fahrverhalten in besonderen Lagen: Bordstein, voller Bus, Gefälle, Zurücksetzen und Schnee.

const _KERB: float = 0.12


## Mit den rechten Rädern über einen Bordstein: Die Räder rollen ab, das Gelenk schlägt nicht an.
func test_kerb_is_climbed_softly() -> void:
	const HARDEST: float = 7.0
	const SPEED: float = 15.0 / 3.6
	for type: BusSpec in BusSpec.types():
		_setup(type.id)
		_get_ready()
		var kerb: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(2.4, _KERB, 6.0)
		kerb.shape = box
		kerb.position = Vector3(2.0, _KERB * 0.5, -20.0)
		_ground.add_child(kerb)
		await _seconds(0.3)
		_push(SPEED, 2)
		var front: BusSection = _bus.sections[0]
		var seat: Vector3 = Vector3(-0.62, 1.2, front.local_z(1.55))
		var last: float = 0.0
		var hardest: float = 0.0
		var steepest: float = 0.0
		for step: int in 1300:
			_hold_speed(SPEED)
			await get_tree().physics_frame
			var climb: float = front.velocity_at(front.global_transform * seat).y
			if step > 0:
				hardest = maxf(hardest, absf(climb - last) * 120.0)
			last = climb
			for section: BusSection in _bus.sections:
				steepest = maxf(steepest, rad_to_deg(absf(asin(section.global_basis.x.y))))
		check(_bus.focus().z < -26.0, "%s: über den Bordstein gefahren (%.0f m)" % [_name(), -_bus.focus().z])
		check(hardest < HARDEST, "%s: Stoß am Fahrersitz %.1f m/s²" % [_name(), hardest])
		check(steepest > 1.0 and steepest < 5.0, "%s: Wanken %.1f°" % [_name(), steepest])
		check(absf(_bus.focus().x) < 0.3, "%s: %.2f m versetzt" % [_name(), _bus.focus().x])
		_finish()


## Ein voller Bus beschleunigt träger, bremst aber ebenso gut und steht wieder auf seinem Niveau.
func test_full_bus_feels_heavier() -> void:
	const PEOPLE: float = 60.0
	var seconds: PackedFloat32Array = []
	var ways: PackedFloat32Array = []
	for load_kg: float in [0.0, PEOPLE * 75.0] as Array[float]:
		_setup(BusSpec.Id.SOLO)
		_get_ready()
		_bus.set_payload([load_kg])
		await _seconds(0.5)
		var sunk: float = -_bus.focus().y
		check(sunk > 0.02 if load_kg > 0.0 else sunk < 0.01, "Sinkt um %.0f mm ein" % (sunk * 1000.0))
		await _seconds(9.0)
		check_near(_bus.focus().y, 0.0, 0.01, "Niveau ausgeglichen")
		_bus.controls.throttle = 1.0
		var elapsed: float = 0.0
		while _bus.speed < 50.0 / 3.6 and elapsed < 40.0:
			await _seconds(0.1)
			elapsed += 0.1
		seconds.append(elapsed)
		_bus.controls.throttle = 0.0
		_bus.controls.brake = 1.0
		var from: Vector3 = _bus.focus()
		await _seconds(4.0)
		ways.append(_bus.focus().distance_to(from))
		_finish()
	check(seconds[1] > seconds[0] + 0.8 and seconds[1] < 22.0, "0–50 km/h in %.1f statt %.1f s" % [seconds[1], seconds[0]])
	check_near(ways[1], ways[0], 1.0, "Bremsweg")


## Bergab ohne Fahrpedal: Der Motor bremst in einem niedrigen Gang mit, ohne hin und her zu schalten.
func test_gearbox_holds_the_gear_downhill() -> void:
	_setup(BusSpec.Id.SOLO, -rad_to_deg(atan(0.06)), 300.0)
	_get_ready()
	await _seconds(0.2)
	_push(50.0 / 3.6, 6)
	var shifts: int = 0
	var before: int = _bus.powertrain.gear
	for _step: int in 120:
		await _seconds(0.1)
		if _bus.powertrain.gear != before:
			shifts += 1
			before = _bus.powertrain.gear
	check(_bus.powertrain.gear <= 4, "Gang %d" % _bus.powertrain.gear)
	check(shifts >= 1 and shifts <= 3, "%d Gangwechsel" % shifts)
	check(_bus.powertrain.rpm > 1400.0, "Motor bremst mit %.0f/min" % _bus.powertrain.rpm)
	_finish()


## Der Reisebus hält bergab mit der Dauerbremse das Tempo.
func test_retarder_holds_the_speed_downhill() -> void:
	const SPEED: float = 60.0
	_setup(BusSpec.Id.COACH, -rad_to_deg(atan(0.08)), 600.0)
	_get_ready()
	await _seconds(0.2)
	_push(SPEED / 3.6, 5)
	_bus.controls.throttle = 0.4
	await _seconds(0.5)
	_bus.controls.throttle = 0.0
	await _seconds(12.0)
	check_near(_bus.speed_kmh(), SPEED, 4.0, "Tempo bergab")
	_bus.controls.brake = 0.4
	await _seconds(3.0)
	_bus.controls.brake = 0.0
	var slower: float = _bus.speed_kmh()
	await _seconds(6.0)
	check(slower < SPEED - 10.0, "Fußbremse wirkt zusätzlich (%.0f km/h)" % slower)
	check_near(_bus.speed_kmh(), slower, 4.0, "Hält das kleinere Tempo")
	_finish()


## Beim Zurücksetzen hält der Knickschutz an, bevor das Gelenk anschlägt; vorwärts geht es weiter.
func test_reversing_stops_before_the_joint_locks() -> void:
	for which: BusSpec.Id in [BusSpec.Id.ARTICULATED, BusSpec.Id.DOUBLE_ARTICULATED] as Array[BusSpec.Id]:
		_setup(which)
		var notices: PackedStringArray = []
		_bus.equipment.notice.connect(func(text: String) -> void: notices.append(text))
		_bus.controls.parking_brake = false
		_bus.powertrain.selector = Powertrain.Selector.REVERSE
		_bus.controls.steering = 0.4
		_bus.controls.throttle = 0.5
		var widest: float = 0.0
		for _step: int in 200:
			await _seconds(0.1)
			for index: int in range(1, _bus.sections.size()):
				widest = maxf(widest, rad_to_deg(absf(_bus.joint_angle(index))))
		check(widest > 40.0 and widest < 53.0, "%s: knickt bis %.0f°" % [_name(), widest])
		check(absf(_bus.speed) < 0.1, "%s: steht (%.1f m/s)" % [_name(), _bus.speed])
		check(notices.size() > 0 and notices[0].begins_with("Knickwinkel"), "%s: Hinweis für den Fahrer" % _name())
		var from: Vector3 = _bus.focus()
		_bus.powertrain.selector = Powertrain.Selector.DRIVE
		await _seconds(6.0)
		check(_bus.focus().distance_to(from) > 5.0, "%s: vorwärts frei" % _name())
		_finish()


## Auf Schnee bleibt der Einschlag bei hohem Tempo begrenzt; der Bus dreht sich nicht ein.
func test_steering_on_snow_keeps_control() -> void:
	const FAST: float = 60.0 / 3.6
	for type: BusSpec in BusSpec.types():
		_setup(type.id)
		_get_ready()
		_bus.set_grip(0.36, 0.36)
		await _seconds(0.3)
		_push(FAST, 6)
		var widest: float = 0.0
		for step: int in 90:
			_hold_speed(FAST)
			_bus.controls.steering = 1.0 if step < 40 else 0.0
			await _seconds(0.1)
			for section: BusSection in _bus.sections:
				var side: float = section.linear_velocity.dot(section.global_basis.x)
				widest = maxf(widest, rad_to_deg(absf(atan2(side, -section.linear_velocity.dot(section.global_basis.z)))))
		check(widest < 12.0, "%s: Schwimmwinkel %.1f°" % [_name(), widest])
		check(_bus.sections[0].angular_velocity.length() < 0.05, "%s: beruhigt sich" % _name())
		_finish()
