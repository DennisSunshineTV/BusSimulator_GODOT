class_name BindingTable
extends VBoxContainer
## Tabelle aller Aktionen; ein Klick auf einen Platz fragt die neue Belegung ab.

const _GROUPS: Dictionary[InputAction.Group, String] = {
	InputAction.Group.DRIVING: "Fahren",
	InputAction.Group.EQUIPMENT: "Bordausrüstung",
	InputAction.Group.VIEW: "Ansicht",
	InputAction.Group.PROGRAM: "Programm",
}
const _SLOT_WIDTH: float = 236.0
const _CAPTURE_SECONDS: float = 6.0

var _buttons: Dictionary[StringName, Array] = {}
var _message: Label
var _scroll: ScrollContainer
var _action: StringName = &""
var _slot: InputAction.Slot = InputAction.Slot.KEY
var _time_left: float = 0.0
## Achsen, die schon beim Öffnen der Abfrage ausgelenkt waren, etwa ein hängender Stick.
var _busy_axes: Array[int] = []


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)


func _ready() -> void:
	_add_header()
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	add_child(_scroll)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 4)
	_scroll.add_child(rows)
	for group: InputAction.Group in _GROUPS:
		var title: Label = UiStyle.label(_GROUPS[group], 17, UiStyle.ACCENT)
		title.custom_minimum_size.y = 40.0
		title.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		rows.add_child(title)
		for action: InputAction in InputActions.all():
			if action.group == group:
				rows.add_child(_create_row(action))
	_message = UiStyle.label("", 16, UiStyle.TEXT_MUTED)
	_message.custom_minimum_size.y = 24.0
	add_child(_message)
	Bindings.changed.connect(refresh)
	Bindings.device_changed.connect(refresh)
	refresh()


func _add_header() -> void:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	add_child(line)
	var gap: Control = Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(gap)
	for caption: String in ["Tastatur und Maus", "Alternative", "Gamepad"]:
		var title: Label = UiStyle.label(caption, 16, UiStyle.TEXT_MUTED)
		title.custom_minimum_size.x = _SLOT_WIDTH
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.add_child(title)
	# Platz der Bildlaufleiste.
	var edge: Control = Control.new()
	edge.custom_minimum_size.x = 8.0
	line.add_child(edge)


func _create_row(action: InputAction) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	var caption: Label = UiStyle.label(action.label, 18)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(caption)
	var buttons: Array[Button] = []
	for slot: int in action.defaults.size():
		var button: Button = Button.new()
		button.custom_minimum_size.x = _SLOT_WIDTH
		button.clip_text = true
		button.disabled = action.is_key_fixed and slot == InputAction.Slot.KEY
		button.pressed.connect(capture.bind(action.id, slot))
		line.add_child(button)
		buttons.append(button)
	_buttons[action.id] = buttons
	var edge: Control = Control.new()
	line.add_child(edge)
	return line


func refresh() -> void:
	for id: StringName in _buttons:
		var bindings: Array[InputBinding] = Bindings.of(id)
		for slot: int in bindings.size():
			var button: Button = _buttons[id][slot]
			button.text = KeyLabel.of_binding(bindings[slot])
	if is_capturing():
		_show_prompt()


func first_button() -> Button:
	return _buttons[InputActions.all()[0].id][0]


func is_capturing() -> bool:
	return _action != &""


## Wartet auf die Eingabe für einen Platz.
func capture(action: StringName, slot: InputAction.Slot) -> void:
	_action = action
	_slot = slot
	_time_left = _CAPTURE_SECONDS
	_busy_axes.clear()
	for axis: int in JOY_AXIS_SDL_MAX:
		if absf(Input.get_joy_axis(Bindings.gamepad, axis as JoyAxis)) > Bindings.AXIS_THRESHOLD:
			_busy_axes.append(axis)
	_show_prompt()


func _show_prompt() -> void:
	var button: Button = _buttons[_action][_slot]
	button.text = "…"
	var wanted: String = "Knopf drücken oder Stick bewegen" if _slot == InputAction.Slot.PAD else "Taste drücken"
	_say("%s: %s.  Esc bricht ab, Entf leert den Platz." % [
		InputActions.find(_action).label, wanted
	], UiStyle.ACCENT)


func _say(text: String, color: Color = UiStyle.TEXT_MUTED) -> void:
	_message.text = text
	_message.add_theme_color_override("font_color", color)


func cancel() -> void:
	_action = &""
	_say("")
	refresh()


func _process(delta: float) -> void:
	if not is_capturing():
		return
	_time_left -= delta
	if _time_left <= 0.0:
		cancel()


func _input(event: InputEvent) -> void:
	if not is_capturing() or event is InputEventMouseMotion:
		return
	get_viewport().set_input_as_handled()
	var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
	if motion != null and absf(motion.axis_value) < Bindings.AXIS_THRESHOLD:
		_busy_axes.erase(motion.axis)
	if not event.is_pressed() or event.is_echo():
		return
	if motion != null and motion.axis in _busy_axes:
		return
	var key: InputEventKey = event as InputEventKey
	if key != null and key.physical_keycode == KEY_ESCAPE:
		cancel()
		return
	if key != null and key.physical_keycode == KEY_DELETE:
		_assign(null)
		return
	var binding: InputBinding = InputBinding.from_event(event)
	if binding != null and InputAction.accepts(_slot, binding):
		_assign(binding)


func _assign(binding: InputBinding) -> void:
	var action: StringName = _action
	_action = &""
	var robbed: StringName = Bindings.assign(action, _slot, binding)
	refresh()
	if robbed == &"":
		_say("")
		return
	_say("%s war „%s“ zugeordnet und fehlt dort jetzt." % [
		KeyLabel.of_binding(binding), InputActions.find(robbed).label
	], UiStyle.ACCENT)
