extends DriveCase
## Der Ton folgt dem Zustand des Busses.

var _sounds: BusSounds


func _begin(which: BusSpec.Id) -> void:
	SoundMixer.setup()
	await SoundLibrary.build(BusSounds.needed(BusSpec.create(which)), get_tree())
	_setup(which)
	_sounds = BusSounds.create(_bus)
	add_child(_sounds)


func _end() -> void:
	_sounds.free()
	_finish()


func test_engine_follows_the_revs() -> void:
	await _begin(BusSpec.Id.SOLO)
	await _seconds(1.0)
	var low: SoundSource = _sounds._engine._coasting[0]
	var high: SoundSource = _sounds._engine._loaded[3]
	check(low.volume_db > high.volume_db + 20.0, "Im Leerlauf klingt die unterste Stufe")
	check_near(low.pitch_scale, _bus.powertrain.rpm / EngineSynth.RPMS[0], 0.05, "Tonhöhe folgt der Drehzahl")
	_get_ready()
	_bus.controls.throttle = 1.0
	var loudest: float = -80.0
	for _step: int in 80:
		await _seconds(0.1)
		loudest = maxf(loudest, high.volume_db)
	check(loudest > -14.0, "Unter Last klingen hohe Drehzahlen: %.1f dB" % loudest)
	check(_sounds._rolling[0]._dry.playing, "Die Reifen rollen")
	_end()


func test_electric_drive_sings_with_the_speed() -> void:
	await _begin(BusSpec.Id.DOUBLE_ARTICULATED)
	await _seconds(0.5)
	check(_sounds._engine == null, "Kein Dieselmotor")
	check(not _sounds._motor._motor.playing, "Im Stand schweigt der Motor")
	_get_ready()
	_push(5.0)
	_bus.controls.throttle = 0.6
	await _seconds(0.5)
	var slow: float = _sounds._motor._motor.pitch_scale
	_push(12.0)
	await _seconds(0.5)
	check(_sounds._motor._motor.pitch_scale > slow * 1.8, "Tonhöhe steigt mit dem Tempo")
	_end()


func test_switches_doors_and_brakes_are_heard() -> void:
	await _begin(BusSpec.Id.SOLO)
	await _seconds(0.5)
	_bus.equipment.toggle_door(0, 0.0)
	await _seconds(0.2)
	check(_sounds._air._opening[0].playing, "Tür öffnet hörbar")
	check(not _sounds._air._opening[1].playing, "Die andere bleibt still")
	_bus.equipment.toggle_door(0, 0.0)
	await _seconds(0.2)
	check(_sounds._air._closing[0].playing, "Tür schließt hörbar")
	_bus.controls.parking_brake = false
	await _seconds(0.1)
	check(_sounds._air._parking_released.playing, "Feststellbremse löst hörbar")
	_bus.controls.horn = true
	await _seconds(0.2)
	check(_sounds._cockpit._horn.playing, "Hupe")
	_bus.controls.horn = false
	await _seconds(0.3)
	check(not _sounds._cockpit._horn.playing, "Hupe verstummt")
	_end()


func test_listener_is_found_inside_and_outside() -> void:
	await _begin(BusSpec.Id.ARTICULATED)
	for section: BusSection in _bus.sections:
		check(_sounds.contains(section.global_transform * Vector3(0.0, 1.6, 0.0)), "Im Wagenteil")
	var front: BusSection = _bus.sections[0]
	var eye: Vector3 = _bus.spec.driver_eye()
	check(
		_sounds.contains(front.global_transform * Vector3(eye.x, eye.y, front.local_z(eye.z))), "Am Fahrerplatz"
	)
	check(not _sounds.contains(front.global_transform * Vector3(3.0, 1.6, 0.0)), "Neben dem Bus")
	check(not _sounds.contains(front.global_transform * Vector3(0.0, 6.0, 0.0)), "Über dem Bus")
	_end()
