class_name PlayCase
extends TestCase
## Grundlage der Tests, die das Spiel bedienen wie ein Spieler.

const MAIN: PackedScene = preload("res://src/app/main.tscn")


func send_key(key: Key, pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await get_tree().process_frame


func tap(key: Key) -> void:
	await send_key(key, true)
	await send_key(key, false)


func tap_pad(button: JoyButton) -> void:
	for pressed: bool in [true, false] as Array[bool]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await get_tree().process_frame


func move_axis(axis: JoyAxis, value: float) -> void:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await get_tree().process_frame


## Drückt die Schaltfläche, deren Beschriftung mit [param text] beginnt.
func press_button(root: Node, text: String) -> void:
	for node: Node in root.find_children("*", "Button", true, false):
		var button: Button = node
		if button.is_visible_in_tree() and button.text.begins_with(text):
			press(button)
			return
	check(false, "Schaltfläche „%s“ vorhanden" % text)


func press(button: BaseButton) -> void:
	if button.toggle_mode:
		button.button_pressed = true
	button.pressed.emit()


func open_main_menu() -> MainMenu:
	LaunchOptions.current().scene = "menu"
	add_child(MAIN.instantiate())
	return await arrive_in_menu()


func arrive_in_menu() -> MainMenu:
	await check_eventually(_scene_is.bind(MainMenu), 30.0, "Hauptmenü geladen")
	return SceneLoader.current_scene as MainMenu


## Startet die gewählte Fahrt und wartet auf die Spielwelt.
func start_drive(menu: MainMenu) -> BusDrive:
	press_button(menu, "Fahrt starten")
	await check_eventually(_scene_is.bind(GameWorld), 60.0, "Spielwelt geladen")
	var world: GameWorld = SceneLoader.current_scene as GameWorld
	check(world != null and world.drive != null, "Fahrt läuft")
	return world.drive if world != null else null


func _scene_is(wanted: GDScript) -> bool:
	return not SceneLoader.is_loading and is_instance_of(SceneLoader.current_scene, wanted)
