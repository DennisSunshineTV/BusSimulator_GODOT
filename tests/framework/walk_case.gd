class_name WalkCase
extends WorldCase
## Grundlage für Tests zu Fuß: der Fahrer steigt aus und läuft mit den echten Tasten.


func _outing() -> DriverOuting:
	return _drive.outing


func _toggle() -> void:
	var was_out: bool = _outing().is_out
	_outing().toggle()
	await check_eventually(func() -> bool: return _outing().is_out != was_out, 4.0, "Wechsel nach draußen oder drinnen")


## Läuft mit den echten Tasten auf ein Ziel zu, bis es erreicht ist.
func _walk_to(goal: Vector3, seconds: float) -> bool:
	var reached: bool = false
	Input.action_press(InputActions.digital_of(InputActions.WALK_FORWARD))
	for _step: int in roundi(seconds * 120.0):
		var way: Vector3 = goal - _outing().body.global_position
		if Vector2(way.x, way.z).length() < 0.3:
			reached = true
			break
		_outing().camera.aim(atan2(-way.x, -way.z))
		await get_tree().physics_frame
	Input.action_release(InputActions.digital_of(InputActions.WALK_FORWARD))
	return reached
