extends TestCase
## Startet die vollständige Anwendung und bedient sie über Tastaturereignisse.

const _MAIN: PackedScene = preload("res://src/app/main.tscn")

var _main: Main


func _start() -> LookdevStage:
	_main = _MAIN.instantiate()
	add_child(_main)
	await check_eventually(
		func() -> bool: return SceneLoader.current_scene != null and not SceneLoader.is_loading,
		20.0, "Startszene bereit"
	)
	return SceneLoader.current_scene as LookdevStage


func _send_key(key: Key, pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await get_tree().process_frame


func _tap(key: Key) -> void:
	await _send_key(key, true)
	await _send_key(key, false)


func test_overlay_and_profile_keys() -> void:
	await _start()
	var overlay: PerformanceOverlay = _main.get_node("PerformanceOverlay")
	check(not overlay.visible, "Anzeige anfangs aus")
	await _tap(KEY_F3)
	check(overlay.visible, "F3 schaltet ein")
	for _frame: int in 5:
		await get_tree().process_frame
	await _tap(KEY_F3)
	check(not overlay.visible, "F3 schaltet aus")

	var before: Graphics.Quality = Graphics.quality
	for _step: int in Graphics.Quality.size():
		await _tap(KEY_F4)
	check_equal(Graphics.quality, before, "Viermal F4 führt zum Ausgangsprofil")


func test_free_camera_moves_and_stops() -> void:
	var stage: LookdevStage = await _start()
	var start: Vector3 = stage.camera.position
	await _send_key(KEY_W, true)
	await get_tree().create_timer(0.4).timeout
	await _send_key(KEY_W, false)
	var travelled: Vector3 = stage.camera.position - start
	check(travelled.length() > 0.5, "Kamera bewegt sich (%.2f m)" % travelled.length())
	check(travelled.normalized().dot(-stage.camera.basis.z) > 0.99, "Bewegung nach vorn")
	await get_tree().create_timer(1.2).timeout
	var resting: Vector3 = stage.camera.position
	await get_tree().create_timer(0.2).timeout
	check(stage.camera.position.distance_to(resting) < 0.001, "Kamera kommt zur Ruhe")


func test_sun_keys_move_the_sun() -> void:
	var stage: LookdevStage = await _start()
	var rig: EnvironmentRig = stage.get_node("EnvironmentRig")
	var before: float = rig.sun_azimuth
	await _send_key(KEY_RIGHT, true)
	await get_tree().create_timer(0.3).timeout
	await _send_key(KEY_RIGHT, false)
	check(rig.sun_azimuth > before, "Sonne wandert nach Westen")
	check_near(
		rig.sun_elevation, 55.0 * sin(deg_to_rad(rig.sun_azimuth - 90.0)), 0.01, "Sonnenbogen"
	)
