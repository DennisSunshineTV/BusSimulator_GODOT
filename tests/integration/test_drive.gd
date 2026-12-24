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


func _tap_pad(button: JoyButton) -> void:
	for pressed: bool in [true, false] as Array[bool]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await get_tree().process_frame


func _move_axis(axis: JoyAxis, value: float) -> void:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await get_tree().process_frame


## Belegt im geöffneten Steuerungsmenü eine Taste um, wie es ein Spieler tut.
func _rebind(menu: ControlsMenu, action: StringName, slot: InputAction.Slot, key: Key) -> void:
	menu.table.capture(action, slot)
	check(menu.table.is_capturing(), "Wartet auf Taste")
	await _tap(key)
	check(not menu.table.is_capturing(), "Eingabe übernommen")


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


## Wetter im Pausenmenü umstellen: Der Wechsel zieht noch in der Pause auf.
func _change_weather() -> void:
	Atmosphere.is_running = true
	Settings.change(SettingKeys.WEATHER, Weather.Kind.DOWNPOUR + 1)
	check_equal(Atmosphere.kind, Weather.Kind.DOWNPOUR, "Neues Wetter gewählt")
	var before: float = Atmosphere.weather.cloud_cover
	var clock: float = Atmosphere.hours
	await get_tree().create_timer(0.6).timeout
	check(Atmosphere.weather.cloud_cover > before, "Himmel zieht sich zu")
	check_equal(Atmosphere.hours, clock, "Die Uhr steht in der Pause")
	Atmosphere.set_weather(Weather.Kind.DOWNPOUR, 0.0)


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
	await _drive_with_gamepad(world.drive)
	await _change_binding(world.drive)

	await _tap(KEY_ESCAPE)
	await _change_weather()
	_press_button(world.drive.pause_menu, "Hauptmenü")
	await check_eventually(_scene_is.bind(MainMenu), 30.0, "Zurück im Hauptmenü")
	check(not get_tree().paused, "Hauptmenü läuft")
	menu = SceneLoader.current_scene as MainMenu
	check_equal(menu.selected_bus(), BusSpec.Id.ARTICULATED, "Auswahl bleibt erhalten")
	GameSession.is_driving = false


func _drive_with_gamepad(drive: BusDrive) -> void:
	var bus: Bus = drive.bus
	await _move_axis(JOY_AXIS_TRIGGER_RIGHT, 0.8)
	await get_tree().create_timer(2.0).timeout
	check(bus.speed > 0.8, "Auslöser gibt Gas (%.1f m/s)" % bus.speed)
	await _move_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _move_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await get_tree().create_timer(2.0).timeout
	await _move_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	check(absf(bus.speed) < 0.3, "Auslöser bremst (%.1f m/s)" % bus.speed)
	await _tap_pad(JOY_BUTTON_A)
	check(not bus.equipment.are_doors_closed(), "A öffnet die Türen")
	await _tap_pad(JOY_BUTTON_A)
	await _tap_pad(JOY_BUTTON_START)
	check(get_tree().paused, "Menüknopf hält das Spiel an")
	await _tap_pad(JOY_BUTTON_B)
	check(not get_tree().paused, "B setzt fort")
	check(not bus.controls.parking_brake, "B im Menü zieht nicht die Bremse")


func _change_binding(drive: BusDrive) -> void:
	await _tap(KEY_ESCAPE)
	_press_button(drive.pause_menu, "Steuerung")
	var menu: ControlsMenu = drive.pause_menu.find_child("ControlsMenu", true, false)
	check(menu.visible, "Steuerungsmenü offen")
	await _rebind(menu, InputActions.LOW_BEAM, InputAction.Slot.KEY, KEY_Z)
	await _rebind(menu, InputActions.LOW_BEAM, InputAction.Slot.KEY, KEY_ESCAPE)
	check(menu.visible, "Esc bricht nur die Abfrage ab")
	menu.show_page(1)
	var deadzone: float = Settings.get_float(SettingKeys.STEER_DEADZONE)
	await _move_axis(JOY_AXIS_LEFT_X, 0.9)
	await _move_axis(JOY_AXIS_LEFT_X, 0.0)
	check_equal(Settings.get_float(SettingKeys.STEER_DEADZONE), deadzone, "Stick verstellt keinen Regler")
	for page: int in 3:
		menu.show_page(page)
		await get_tree().process_frame
	await _tap(KEY_ESCAPE)
	check(not menu.visible and get_tree().paused, "Esc führt zurück ins Pausenmenü")
	await _tap(KEY_ESCAPE)
	check(not get_tree().paused, "Weiter geht es")
	await _tap(KEY_Z)
	check(drive.bus.equipment.low_beam, "Neue Taste schaltet das Licht")
	await _tap(KEY_L)
	check(drive.bus.equipment.low_beam, "Alte Taste ist frei")
	Bindings.reset()
