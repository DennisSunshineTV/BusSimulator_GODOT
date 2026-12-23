extends Node
## Autoload [code]Display[/code]: Fenstermodus, VSync und Bildratenlimit.

const _WINDOW_MODES: Array[Window.Mode] = [
	Window.MODE_WINDOWED, Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN
]
const _WINDOWED_INDEX: int = 0
const _FULLSCREEN_INDEX: int = 1
const _VSYNC_MODES: Array[DisplayServer.VSyncMode] = [
	DisplayServer.VSYNC_DISABLED,
	DisplayServer.VSYNC_ENABLED,
	DisplayServer.VSYNC_ADAPTIVE,
	DisplayServer.VSYNC_MAILBOX,
]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	InputActions.register_defaults()
	Settings.changed.connect(_on_setting_changed)
	_apply_window_mode()
	_apply_vsync()
	_apply_fps_limit()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.TOGGLE_FULLSCREEN):
		var windowed: bool = Settings.get_int(SettingKeys.WINDOW_MODE) == _WINDOWED_INDEX
		Settings.change(
			SettingKeys.WINDOW_MODE, _FULLSCREEN_INDEX if windowed else _WINDOWED_INDEX
		)
		get_viewport().set_input_as_handled()


func _on_setting_changed(key: StringName, _value: Variant) -> void:
	match key:
		SettingKeys.WINDOW_MODE:
			_apply_window_mode()
		SettingKeys.VSYNC:
			_apply_vsync()
		SettingKeys.FPS_LIMIT:
			_apply_fps_limit()


func _apply_window_mode() -> void:
	# Im Editor eingebettet bestimmt der Editor die Fenstergröße.
	if _is_headless() or Engine.is_embedded_in_editor():
		return
	var mode: Window.Mode = _WINDOW_MODES[Settings.get_int(SettingKeys.WINDOW_MODE)]
	if get_window().mode != mode:
		get_window().mode = mode


func _apply_vsync() -> void:
	if not _is_headless():
		DisplayServer.window_set_vsync_mode(_VSYNC_MODES[Settings.get_int(SettingKeys.VSYNC)])


func _apply_fps_limit() -> void:
	Engine.max_fps = Settings.get_int(SettingKeys.FPS_LIMIT)


func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless"
