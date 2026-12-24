extends TestCase
## Fährt alle Busse auf einer Prüffläche und misst ihr Fahrverhalten.

## Die Prüffläche reicht 1000 m weit; Schnellfahrten beginnen an ihrem Rand.
const _RUNWAY: float = 940.0

var _ground: StaticBody3D
var _bus: Bus


func _setup(which: BusSpec.Id, slope_degrees: float = 0.0, start: float = 0.0) -> void:
	_ground = StaticBody3D.new()
	_ground.collision_layer = 2
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	_ground.add_child(shape)
	add_child(_ground)
	_ground.rotation_degrees.x = slope_degrees
	_bus = Bus.create(which)
	add_child(_bus)
	var anchors: PackedVector3Array = []
	for station: float in _bus.anchor_stations():
		anchors.append(_ground.global_basis * Vector3(0.0, 0.0, station + start))
	_bus.place(anchors)
	_bus.set_frozen(false)


func _finish() -> void:
	_bus.free()
	_ground.free()


func _seconds(duration: float) -> void:
	for _step: int in roundi(duration * 120.0):
		await get_tree().physics_frame


func _name() -> String:
	return _bus.spec.display_name


## Fährt mit gehaltenem Tempo und liefert die Bahn der ersten Achse.
func _hold_speed(target: float) -> void:
	var error: float = target - _bus.speed
	_bus.controls.throttle = clampf(error * 0.6, 0.0, 1.0)
	_bus.controls.brake = clampf(-error * 0.3 - 0.1, 0.0, 1.0)


func test_buses_rest_level() -> void:
	for which: int in BusSpec.KEYS.size():
		_setup(which as BusSpec.Id)
		await _seconds(8.0)
		for section: BusSection in _bus.sections:
			check_near(section.global_position.y, 0.0, 0.02, "%s: Höhe %s" % [_name(), section.name])
			check(section.global_basis.y.y > 0.9999, "%s: %s steht gerade" % [_name(), section.name])
			check(section.linear_velocity.length() < 0.01, "%s: Ruhe" % _name())
		check(absf(_bus.sections[0].global_position.x) < 0.02, "%s: kein Wandern" % _name())
		_finish()


func test_acceleration_and_braking() -> void:
	for which: int in BusSpec.KEYS.size():
		_setup(which as BusSpec.Id)
		await _seconds(1.0)
		_bus.controls.parking_brake = false
		_bus.powertrain.selector = Powertrain.Selector.DRIVE
		_bus.controls.throttle = 1.0
		var elapsed: float = 0.0
		while _bus.speed < 50.0 / 3.6 and elapsed < 40.0:
			await _seconds(0.1)
			elapsed += 0.1
		check(elapsed > 8.0 and elapsed < 25.0, "%s: 0–50 km/h in %.1f s" % [_name(), elapsed])
		_bus.controls.throttle = 0.0
		_bus.controls.brake = 1.0
		var start: Vector3 = _bus.focus()
		var speed: float = _bus.speed
		await _seconds(6.0)
		var distance: float = _bus.focus().distance_to(start)
		check(_bus.speed_kmh() < 0.1, "%s: steht nach Vollbremsung" % _name())
		check(distance < speed * speed / (2.0 * 5.0) + 4.0, "%s: Bremsweg %.1f m" % [_name(), distance])
		check(absf(_bus.focus().x) < 0.5, "%s: bleibt in der Spur" % _name())
		_finish()


## Bremsweg aus 50 km/h bei der Haftung dieses Bodens.
func _stopping_distance(ground: GroundCondition) -> float:
	_setup(BusSpec.Id.SOLO)
	_bus.set_grip(ground.grip(), ground.field_grip())
	await _seconds(1.0)
	_bus.controls.parking_brake = false
	for section: BusSection in _bus.sections:
		section.linear_velocity = Vector3(0.0, 0.0, -13.9)
	await _seconds(0.2)
	var from: float = _bus.sections[0].global_position.z
	_bus.controls.brake = 1.0
	var waited: float = 0.0
	while absf(_bus.speed) > 0.1 and waited < 20.0:
		await _seconds(0.05)
		waited += 0.05
	var distance: float = absf(_bus.sections[0].global_position.z - from)
	check(absf(_bus.sections[0].global_position.x) < 0.6, "Bus bleibt beim Bremsen in der Spur")
	_finish()
	return distance


func test_weather_lengthens_braking() -> void:
	var ground: GroundCondition = GroundCondition.new()
	var dry: float = await _stopping_distance(ground)
	ground.settle(Weather.create(Weather.Kind.RAIN), 12.0)
	var wet: float = await _stopping_distance(ground)
	ground.settle(Weather.create(Weather.Kind.SNOW), -3.0)
	var snowy: float = await _stopping_distance(ground)
	check(dry > 12.0 and dry < 22.0, "Trocken %.1f m" % dry)
	check(wet >= dry * 0.99 and wet < dry * 1.7, "Nass %.1f m" % wet)
	check(snowy > dry * 1.5 and snowy < 60.0, "Verschneit %.1f m" % snowy)


func test_top_speed_is_limited() -> void:
	for which: BusSpec.Id in [BusSpec.Id.SOLO, BusSpec.Id.COACH] as Array[BusSpec.Id]:
		_setup(which, 0.0, _RUNWAY)
		_bus.controls.parking_brake = false
		_bus.powertrain.selector = Powertrain.Selector.DRIVE
		_bus.controls.throttle = 1.0
		await _seconds(50.0)
		check_near(_bus.speed_kmh(), _bus.spec.top_speed_kmh, 4.0, "%s: Höchstgeschwindigkeit" % _name())
		_finish()


func test_full_lock_turning_circle() -> void:
	for which: int in BusSpec.KEYS.size():
		_setup(which as BusSpec.Id)
		_bus.controls.parking_brake = false
		_bus.powertrain.selector = Powertrain.Selector.DRIVE
		_bus.controls.steering = 1.0
		var low: Vector2 = Vector2.INF
		var high: Vector2 = -Vector2.INF
		for step: int in 420:
			_hold_speed(2.6)
			await _seconds(0.1)
			if step < 220:
				continue
			var place: Vector3 = _bus.sections[0].global_transform * Vector3(
				-BusSpec.WIDTH * 0.5, 0.0, -_bus.spec.segments[0].middle()
			)
			low = low.min(Vector2(place.x, place.z))
			high = high.max(Vector2(place.x, place.z))
		var diameter: float = (high - low).x
		check(
			diameter > 17.0 and diameter < 25.0, "%s: Wendekreis %.1f m" % [_name(), diameter]
		)
		for index: int in range(1, _bus.sections.size()):
			var bend: float = rad_to_deg(absf(_bus.joint_angle(index)))
			check(bend < 49.0, "%s: Gelenk %d bei %.0f°" % [_name(), index, bend])
		_finish()


func test_quick_swerve_stays_upright() -> void:
	for which: int in BusSpec.KEYS.size():
		_setup(which as BusSpec.Id)
		_bus.controls.parking_brake = false
		_bus.powertrain.selector = Powertrain.Selector.DRIVE
		for _step: int in 300:
			_hold_speed(17.0)
			await _seconds(0.1)
		var lowest: float = 1.0
		var widest: float = 0.0
		for step: int in 80:
			_hold_speed(17.0)
			_bus.controls.steering = [1.0, -1.0, 0.0, 0.0][floori(step / 20.0)]
			await _seconds(0.1)
			for section: BusSection in _bus.sections:
				lowest = minf(lowest, section.global_basis.y.y)
			for index: int in range(1, _bus.sections.size()):
				widest = maxf(widest, rad_to_deg(absf(_bus.joint_angle(index))))
		check(lowest > cos(deg_to_rad(8.0)), "%s: Wanken %.1f°" % [_name(), rad_to_deg(acos(lowest))])
		check(widest < 25.0, "%s: Knicken %.1f°" % [_name(), widest])
		check(_bus.sections[0].angular_velocity.length() < 0.08, "%s: beruhigt sich" % _name())
		_finish()


func test_parking_brake_holds_on_slope() -> void:
	for which: int in BusSpec.KEYS.size():
		_setup(which as BusSpec.Id, 7.0)
		await _seconds(2.0)
		var start: Vector3 = _bus.focus()
		await _seconds(8.0)
		check(
			_bus.focus().distance_to(start) < 0.03,
			"%s: rollt %.3f m am 12-%%-Hang" % [_name(), _bus.focus().distance_to(start)]
		)
		_finish()


func test_hill_start() -> void:
	_setup(BusSpec.Id.DOUBLE_ARTICULATED, 7.0)
	_bus.powertrain.selector = Powertrain.Selector.DRIVE
	await _seconds(1.0)
	_bus.controls.parking_brake = false
	_bus.controls.throttle = 1.0
	await _seconds(15.0)
	check(_bus.speed_kmh() > 15.0, "Anfahren am Berg: %.1f km/h" % _bus.speed_kmh())
	_finish()


## Fahrgäste merken eine Vollbremsung, aber weder sanftes Anfahren noch normales Bremsen.
func test_passengers_feel_rough_driving() -> void:
	_setup(BusSpec.Id.SOLO)
	await _seconds(1.0)
	var monitor: RideMonitor = RideMonitor.new()
	_bus.controls.parking_brake = false
	_bus.powertrain.selector = Powertrain.Selector.DRIVE
	await _ride(monitor, 0.7, 0.0, 9.0)
	await _ride(monitor, 0.0, 0.22, 12.0)
	check_equal(monitor.counts.values().max(), 0, "Sanfte Fahrt ohne Beanstandung: %s" % monitor.counts)
	await _ride(monitor, 1.0, 0.0, 12.0)
	await _ride(monitor, 0.0, 1.0, 6.0)
	check_equal(monitor.counts[RideMonitor.Kind.HARD_BRAKE], 1, "Eine Vollbremsung zählt einmal")
	check_equal(monitor.counts[RideMonitor.Kind.HARD_START], 0, "Zurückfedern ist kein Anfahren")
	check_equal(monitor.counts[RideMonitor.Kind.SPEEDING], 0, "Tempo eingehalten")
	_finish()


func _ride(monitor: RideMonitor, throttle: float, brake: float, duration: float) -> void:
	_bus.controls.throttle = throttle
	_bus.controls.brake = brake
	for _step: int in roundi(duration * 60.0):
		await get_tree().physics_frame
		await get_tree().physics_frame
		monitor.update(_bus, 100.0, 1.0 / 60.0)


func test_reverse() -> void:
	_setup(BusSpec.Id.SOLO)
	_bus.powertrain.selector = Powertrain.Selector.REVERSE
	_bus.controls.parking_brake = false
	_bus.controls.throttle = 0.6
	await _seconds(8.0)
	check(_bus.speed < -2.0 and _bus.speed > -5.0, "Rückwärts %.1f m/s" % _bus.speed)
	_finish()
