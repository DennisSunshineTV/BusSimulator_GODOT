extends TestCase
## Startet die vollständige Anwendung und bedient sie über Tastaturereignisse.

const _MAIN: PackedScene = preload("res://src/app/main.tscn")

var _main: Main


func _start(scene: String) -> GameScene:
	LaunchOptions.current().scene = scene
	_main = _MAIN.instantiate()
	add_child(_main)
	await check_eventually(
		func() -> bool: return SceneLoader.current_scene != null and not SceneLoader.is_loading,
		60.0, "Startszene bereit"
	)
	return null if SceneLoader.is_loading else SceneLoader.current_scene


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
	await _start("lookdev")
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
	var stage: LookdevStage = await _start("lookdev") as LookdevStage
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
	var stage: LookdevStage = await _start("lookdev") as LookdevStage
	var sun: DirectionalLight3D = stage.get_node("EnvironmentRig/Sun")
	var before: float = Atmosphere.hours
	var direction: Vector3 = sun.basis.z
	await _send_key(KEY_RIGHT, true)
	await get_tree().create_timer(0.3).timeout
	await _send_key(KEY_RIGHT, false)
	check(Atmosphere.hours > before, "Uhrzeit rückt vor")
	check(sun.basis.z.x < direction.x, "Sonne wandert nach Westen")
	Atmosphere.apply_settings()


## Wetter und Tageszeit müssen in der laufenden Spielwelt ankommen.
func _check_weather(world: GameWorld) -> void:
	var rig: EnvironmentRig = world.environment_rig
	var environment: Environment = (rig.get_node("WorldEnvironment") as WorldEnvironment).environment
	var mirror: Environment = rig.create_plain_environment()
	Atmosphere.hours = 13.0
	Atmosphere.set_weather(Weather.Kind.CLEAR, 0.0)
	rig.refresh()
	var bright: float = rig.sunshine
	var clear_fog: float = environment.fog_density
	Atmosphere.set_weather(Weather.Kind.FOG, 0.0)
	rig.refresh()
	check(rig.sunshine < bright * 0.3, "Nebel verschluckt die Sonne")
	check(environment.fog_density > clear_fog * 30.0, "Nebel ist dicht")
	check(mirror.fog_density >= environment.fog_density, "Spiegel zeigen denselben Nebel")
	Atmosphere.set_weather(Weather.Kind.CLEAR, 0.0)
	Atmosphere.hours = 0.5
	rig.refresh()
	check(rig.sunshine < bright * 0.1, "Nachts nur Mondlicht")
	check(environment.tonemap_exposure > 2.0, "Das Auge gewöhnt sich an die Nacht")
	Atmosphere.apply_settings()
	rig.refresh()


func test_world_starts_and_streams() -> void:
	var world: GameWorld = await _start("world") as GameWorld
	check(world != null, "Spielwelt ist die Startszene")
	if world == null:
		return
	check(world.streamer.is_idle(), "Umgebung vollständig geladen")
	_check_weather(world)
	var before: int = world.streamer.loaded_tile_count()
	check(before > 50, "Kacheln geladen (%d)" % before)
	# Quer durch das Gebiet springen: alte Kacheln müssen verschwinden, neue kommen.
	for target: Vector2 in [Vector2(2590, -640), Vector2(-2418, 500)] as Array[Vector2]:
		world.streamer.set_process(false)
		world.streamer.update_focus(Vector3(target.x, 200.0, target.y))
		await check_eventually(world.streamer.is_idle, 40.0, "Kacheln um %s geladen" % target)
		check(world.streamer.loaded_tile_count() < before * 2, "Entfernte Kacheln entladen")
