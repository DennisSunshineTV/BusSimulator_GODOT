extends TestCase
## Vom Hauptmenü in die Fahrt und zurück, bedient wie von einem Spieler.

const _MAIN: PackedScene = preload("res://src/app/main.tscn")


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


func _press_button(root: Node, text: String) -> void:
	for node: Node in root.find_children("*", "Button", true, false):
		var button: Button = node
		if button.text == text:
			button.button_pressed = true
			button.pressed.emit()
			return
	check(false, "Schaltfläche „%s“ vorhanden" % text)


func _scene_is(wanted: GDScript) -> bool:
	return not SceneLoader.is_loading and is_instance_of(SceneLoader.current_scene, wanted)


func test_menu_drive_pause_and_back() -> void:
	LaunchOptions.current().scene = "menu"
	add_child(_MAIN.instantiate())
	await check_eventually(_scene_is.bind(MainMenu), 20.0, "Hauptmenü geladen")
	var menu: MainMenu = SceneLoader.current_scene as MainMenu
	if menu == null:
		return
	for spec: BusSpec in BusSpec.all():
		_press_button(menu, spec.display_name)
		check_equal(menu.selected_bus(), spec.id, "%s ausgewählt" % spec.display_name)
	_press_button(menu, BusSpec.create(BusSpec.Id.ARTICULATED).display_name)
	_press_button(menu, "Fahrt starten")
	await check_eventually(_scene_is.bind(GameWorld), 60.0, "Spielwelt geladen")
	var world: GameWorld = SceneLoader.current_scene as GameWorld
	if world == null or world.drive == null:
		check(false, "Fahrt läuft")
		return
	var bus: Bus = world.drive.bus
	check_equal(bus.spec.id, BusSpec.Id.ARTICULATED, "Gewählter Bus fährt")

	await _tap(KEY_F)
	await _tap(KEY_SPACE)
	check(not bus.controls.parking_brake, "Feststellbremse gelöst")
	await _send_key(KEY_W, true)
	await get_tree().create_timer(3.0).timeout
	await _send_key(KEY_W, false)
	check(bus.speed > 1.0, "Bus fährt an (%.1f m/s)" % bus.speed)
	await _send_key(KEY_S, true)
	await get_tree().create_timer(3.0).timeout
	await _send_key(KEY_S, false)
	check(absf(bus.speed) < 0.3, "Bus hält an (%.1f m/s)" % bus.speed)

	var view: BusCamera.View = world.drive.camera.view
	await _tap(KEY_C)
	check(world.drive.camera.view != view, "Ansicht gewechselt")

	await _tap(KEY_ESCAPE)
	check(get_tree().paused and world.drive.pause_menu.visible, "Pause hält das Spiel an")
	await _tap(KEY_ESCAPE)
	check(not get_tree().paused, "Pause beendet")
	await _tap(KEY_ESCAPE)
	_press_button(world.drive.pause_menu, "Hauptmenü")
	await check_eventually(_scene_is.bind(MainMenu), 30.0, "Zurück im Hauptmenü")
	check(not get_tree().paused, "Hauptmenü läuft")
	menu = SceneLoader.current_scene as MainMenu
	check_equal(menu.selected_bus(), BusSpec.Id.ARTICULATED, "Auswahl bleibt erhalten")
	GameSession.is_driving = false
