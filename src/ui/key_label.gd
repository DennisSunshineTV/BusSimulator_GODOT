class_name KeyLabel
extends RefCounted
## Beschriftung von Belegungen: Tasten nach der Tastatur des Spielers, Knöpfe nach
## der Bauart des Gamepads.

enum Pad { XBOX, PLAYSTATION, NINTENDO }

const EMPTY: String = "–"
# Gepackte Listen in konstanten Wörterbüchern bringen Godot 4.8 zum Absturz.
const _FACE: Dictionary[Pad, Array] = {
	Pad.XBOX: ["A", "B", "X", "Y"],
	Pad.PLAYSTATION: ["Kreuz", "Kreis", "Quadrat", "Dreieck"],
	Pad.NINTENDO: ["B", "A", "Y", "X"],
}
const _SHOULDERS: Dictionary[Pad, Array] = {
	Pad.XBOX: ["LB", "RB", "LT", "RT"],
	Pad.PLAYSTATION: ["L1", "R1", "L2", "R2"],
	Pad.NINTENDO: ["L", "R", "ZL", "ZR"],
}
const _MENU_BUTTONS: Dictionary[Pad, Array] = {
	Pad.XBOX: ["Ansicht", "Xbox", "Menü"],
	Pad.PLAYSTATION: ["Create", "PS", "Options"],
	Pad.NINTENDO: ["Minus", "Home", "Plus"],
}
const _PLAYSTATION_NAMES: PackedStringArray = ["ps3", "ps4", "ps5", "dualsense", "dualshock", "sony", "playstation"]
const _NINTENDO_NAMES: PackedStringArray = ["nintendo", "switch", "joy-con"]
const _KEY_NAMES: Dictionary[String, String] = {
	"Space": "Leertaste",
	"Escape": "Esc",
	"Backspace": "Rücktaste",
	"Shift": "Umschalt",
	"Ctrl": "Strg",
	"Enter": "Eingabe",
	"Left": "Pfeil links",
	"Right": "Pfeil rechts",
	"Up": "Pfeil hoch",
	"Down": "Pfeil runter",
	"Insert": "Einfg",
	"Delete": "Entf",
	"Home": "Pos1",
	"End": "Ende",
	"PageUp": "Bild auf",
	"PageDown": "Bild ab",
	"CapsLock": "Feststelltaste",
}


## Belegung für das zuletzt benutzte Gerät; ersatzweise die der Tastatur.
static func of(action: StringName) -> String:
	var bindings: Array[InputBinding] = Bindings.of(action)
	if Bindings.is_gamepad_active and bindings[InputAction.Slot.PAD] != null:
		return of_binding(bindings[InputAction.Slot.PAD])
	for slot: InputAction.Slot in [
		InputAction.Slot.KEY, InputAction.Slot.KEY_ALTERNATIVE, InputAction.Slot.PAD
	] as Array[InputAction.Slot]:
		if bindings[slot] != null:
			return of_binding(bindings[slot])
	return EMPTY


static func of_binding(binding: InputBinding) -> String:
	if binding == null:
		return EMPTY
	match binding.kind:
		InputBinding.Kind.KEY:
			return _key(binding.code as Key)
		InputBinding.Kind.MOUSE:
			return _mouse(binding.code)
		InputBinding.Kind.PAD_BUTTON:
			return _button(binding.code)
	return _axis(binding.code, binding.direction)


static func pad_type(device_name: String) -> Pad:
	var lower: String = device_name.to_lower()
	for part: String in _PLAYSTATION_NAMES:
		if part in lower:
			return Pad.PLAYSTATION
	for part: String in _NINTENDO_NAMES:
		if part in lower:
			return Pad.NINTENDO
	return Pad.XBOX


static func _key(physical: Key) -> String:
	var code: Key = physical
	if DisplayServer.get_name() != "headless":
		code = DisplayServer.keyboard_get_keycode_from_physical(physical)
	var text: String = OS.get_keycode_string(code)
	if text.begins_with("Kp "):
		return "Num " + text.trim_prefix("Kp ")
	return _KEY_NAMES.get(text, text)


static func _mouse(button: int) -> String:
	match button:
		MOUSE_BUTTON_RIGHT:
			return "Maus rechts"
		MOUSE_BUTTON_MIDDLE:
			return "Maus Mitte"
		MOUSE_BUTTON_XBUTTON1:
			return "Maus 4"
	return "Maus 5"


static func _button(button: int) -> String:
	match button:
		JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y:
			return _pick(_FACE, button)
		JOY_BUTTON_BACK, JOY_BUTTON_GUIDE, JOY_BUTTON_START:
			return _pick(_MENU_BUTTONS, button - JOY_BUTTON_BACK)
		JOY_BUTTON_LEFT_STICK:
			return "Linker Stick drücken"
		JOY_BUTTON_RIGHT_STICK:
			return "Rechter Stick drücken"
		JOY_BUTTON_LEFT_SHOULDER:
			return _pick(_SHOULDERS, 0)
		JOY_BUTTON_RIGHT_SHOULDER:
			return _pick(_SHOULDERS, 1)
		JOY_BUTTON_DPAD_UP:
			return "Steuerkreuz ▲"
		JOY_BUTTON_DPAD_DOWN:
			return "Steuerkreuz ▼"
		JOY_BUTTON_DPAD_LEFT:
			return "Steuerkreuz ◀"
		JOY_BUTTON_DPAD_RIGHT:
			return "Steuerkreuz ▶"
	return "Knopf %d" % (button + 1)


static func _axis(axis: int, direction: int) -> String:
	match axis:
		JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_X:
			return _stick(axis) + (" ▶" if direction > 0 else " ◀")
		JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_Y:
			return _stick(axis) + (" ▼" if direction > 0 else " ▲")
		JOY_AXIS_TRIGGER_LEFT:
			return _pick(_SHOULDERS, 2)
		JOY_AXIS_TRIGGER_RIGHT:
			return _pick(_SHOULDERS, 3)
	return "Achse %d %s" % [axis + 1, "+" if direction > 0 else "−"]


## Name eines Knopfs nach der Bauart des benutzten Gamepads.
static func _pick(names: Dictionary[Pad, Array], index: int) -> String:
	return names[pad_type(Bindings.gamepad_name())][index]


static func _stick(axis: int) -> String:
	return "Linker Stick" if axis < JOY_AXIS_RIGHT_X else "Rechter Stick"
