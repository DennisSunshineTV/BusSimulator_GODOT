class_name KeyLabel
extends RefCounted
## Beschriftung von Tasten nach der Tastaturbelegung des Spielers.


static func of(action: StringName) -> String:
	for event: InputEvent in InputMap.action_get_events(action):
		var key: InputEventKey = event as InputEventKey
		if key == null:
			continue
		var code: Key = key.physical_keycode
		if DisplayServer.get_name() != "headless":
			code = DisplayServer.keyboard_get_keycode_from_physical(code)
		return _translate(OS.get_keycode_string(code))
	return "–"


static func _translate(text: String) -> String:
	match text:
		"Space":
			return "Leertaste"
		"Escape":
			return "Esc"
		"Backspace":
			return "Rücktaste"
	return text
