class_name InputBinding
extends RefCounted
## Eine einzelne Belegung: Taste, Maustaste, Gamepad-Knopf oder Achsenrichtung.
##
## Als Text steht sie kurz und lesbar in den Einstellungen, etwa [code]key:87[/code]
## oder [code]axis:5+[/code].

enum Kind { KEY, MOUSE, PAD_BUTTON, PAD_AXIS }

const _NAMES: Dictionary[String, Kind] = {
	"key": Kind.KEY, "mouse": Kind.MOUSE, "pad": Kind.PAD_BUTTON, "axis": Kind.PAD_AXIS,
}
## Mausrad und linke Taste gehören Zoom und Oberfläche.
const _MOUSE_BUTTONS: Array[int] = [
	MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2,
]

var kind: Kind
var code: int
## Richtung einer Achse, -1 oder 1.
var direction: int = 1


static func create(p_kind: Kind, p_code: int, p_direction: int = 1) -> InputBinding:
	var binding: InputBinding = InputBinding.new()
	binding.kind = p_kind
	binding.code = p_code
	binding.direction = p_direction
	return binding


static func key(code_: Key) -> InputBinding:
	return create(Kind.KEY, code_)


static func pad(button: JoyButton) -> InputBinding:
	return create(Kind.PAD_BUTTON, button)


static func axis(axis_: JoyAxis, p_direction: int) -> InputBinding:
	return create(Kind.PAD_AXIS, axis_, p_direction)


## Belegung zu einem gedrückten Eingabeereignis oder [code]null[/code].
static func from_event(event: InputEvent) -> InputBinding:
	var key_event: InputEventKey = event as InputEventKey
	if key_event != null and key_event.physical_keycode != KEY_NONE:
		return create(Kind.KEY, key_event.physical_keycode)
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse != null and mouse.button_index in _MOUSE_BUTTONS:
		return create(Kind.MOUSE, mouse.button_index)
	var button: InputEventJoypadButton = event as InputEventJoypadButton
	if button != null:
		return create(Kind.PAD_BUTTON, button.button_index)
	var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
	if motion != null:
		return create(Kind.PAD_AXIS, motion.axis, 1 if motion.axis_value >= 0.0 else -1)
	return null


## Liest die Textform; [code]null[/code] bei unbrauchbarem Inhalt.
static func parse(text: String) -> InputBinding:
	var type: String = text.get_slice(":", 0)
	var value: String = text.substr(type.length() + 1)
	if not _NAMES.has(type):
		return null
	var found: Kind = _NAMES[type]
	var sign_: int = 1
	if found == Kind.PAD_AXIS:
		if not (value.ends_with("+") or value.ends_with("-")):
			return null
		sign_ = -1 if value.ends_with("-") else 1
		value = value.left(-1)
	if not value.is_valid_int():
		return null
	var number: int = value.to_int()
	var is_valid: bool = false
	match found:
		Kind.KEY:
			is_valid = number > 0 and not OS.get_keycode_string(number as Key).is_empty()
		Kind.MOUSE:
			is_valid = number in _MOUSE_BUTTONS
		Kind.PAD_BUTTON:
			is_valid = number >= 0 and number < JOY_BUTTON_MAX
		Kind.PAD_AXIS:
			is_valid = number >= 0 and number < JOY_AXIS_MAX
	return create(found, number, sign_) if is_valid else null


func to_text() -> String:
	var type: String = _NAMES.find_key(kind)
	var suffix: String = ""
	if kind == Kind.PAD_AXIS:
		suffix = "+" if direction > 0 else "-"
	return "%s:%d%s" % [type, code, suffix]


func is_gamepad() -> bool:
	return kind == Kind.PAD_BUTTON or kind == Kind.PAD_AXIS


func equals(other: InputBinding) -> bool:
	return other != null and to_text() == other.to_text()


## Ereignis für die [InputMap]; gilt für jedes angeschlossene Gerät.
func to_event() -> InputEvent:
	match kind:
		Kind.KEY:
			var key_event: InputEventKey = InputEventKey.new()
			key_event.physical_keycode = code as Key
			return key_event
		Kind.MOUSE:
			var mouse: InputEventMouseButton = InputEventMouseButton.new()
			mouse.button_index = code as MouseButton
			mouse.device = -1
			return mouse
		Kind.PAD_BUTTON:
			var button: InputEventJoypadButton = InputEventJoypadButton.new()
			button.button_index = code as JoyButton
			button.device = -1
			return button
	var motion: InputEventJoypadMotion = InputEventJoypadMotion.new()
	motion.axis = code as JoyAxis
	motion.axis_value = direction
	motion.device = -1
	return motion
