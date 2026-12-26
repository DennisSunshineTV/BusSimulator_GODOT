extends WalkCase
## Der Fahrer steigt aus und wieder ein.


func test_driver_gets_out_and_back_in() -> void:
	for type: BusSpec in BusSpec.types():
		await _setup(type.id, GameSession.start_points()[0])
		await _seconds(1.0)
		await _toggle()
		var label: String = type.display_name
		if not _outing().is_out:
			_drive.free()
			continue
		await _seconds(1.0)
		check(_drive.bus.controls.parking_brake, "%s: Feststellbremse hält" % label)
		check(_outing().body.is_on_floor(), "%s: Fahrer steht" % label)
		check(_outing().is_near_bus(), "%s: neben dem Bus" % label)
		check(_drive.bus.equipment.door_wanted[0], "%s: Tür ist offen" % label)
		var before: Vector3 = _outing().body.global_position
		await _walk_to(before + _drive.bus.sections[0].global_basis.x * 1.0, 3.0)
		check(_outing().body.global_position.distance_to(before) > 0.5, "%s: Fahrer geht" % label)
		await _toggle()
		check(not _outing().is_out and _outing().body == null, "%s: wieder am Steuer" % label)
		check(not _drive.bus.equipment.door_wanted[0], "%s: Tür schließt wieder" % label)
		_drive.free()


## An einem Ort, dessen Boden noch lädt, wartet der Fahrer, statt durch die Welt zu fallen.
func test_driver_waits_for_the_ground() -> void:
	await _setup(BusSpec.Id.SOLO, GameSession.start_points()[0])
	await _toggle()
	var here: Vector3 = _outing().place()
	var far: Vector3 = here
	for start: GameSession.StartPoint in GameSession.start_points():
		if start.stop.kerb.distance_to(here) > far.distance_to(here):
			far = start.stop.kerb
	_outing().body.place(far + Vector3.UP * 0.3)
	await _seconds(2.0)
	await check_eventually(_drive.is_ground_firm, 30.0, "Boden lädt")
	await _seconds(1.0)
	check(_outing().body.is_on_floor(), "Fahrer steht")
	check_near(_outing().body.global_position.y, far.y, 0.5, "Höhe an der Haltestelle")
	_drive.free()


## Weit weg vom Bus kann niemand einsteigen, während der Fahrt niemand aussteigen.
func test_boarding_has_conditions() -> void:
	await _setup(BusSpec.Id.SOLO, GameSession.start_points()[0])
	await _toggle()
	_outing().body.place(_outing().body.global_position + _drive.bus.sections[0].global_basis.x * 12.0 + Vector3.UP * 3.0)
	_outing().toggle()
	await _seconds(1.5)
	check(_outing().is_out, "Aus der Ferne geht das Einsteigen nicht")
	_outing().return_to_seat()
	await _wait_for_ground()
	_drive.bus.controls.parking_brake = false
	for section: BusSection in _drive.bus.sections:
		section.linear_velocity = -section.global_basis.z * 5.0
	await _seconds(0.1)
	_outing().toggle()
	await _seconds(1.5)
	check(not _outing().is_out, "Während der Fahrt bleibt der Fahrer sitzen")
	_drive.free()
