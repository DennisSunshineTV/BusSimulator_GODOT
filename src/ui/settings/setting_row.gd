class_name SettingRow
extends HBoxContainer
## Bedienelement für eine Einstellung, erzeugt aus ihrer [SettingDefinition].

const _CONTROL_WIDTH: float = 480.0
const _NUMBER_WIDTH: float = 96.0
const _LEAST_HEIGHT: float = 48.0

var _definition: SettingDefinition
var _caption: Label
var _number: Label
var _slider: HSlider
var _switch: ToggleSwitch
var _choices: Segments


func setup(key: StringName, control_width: float = _CONTROL_WIDTH) -> SettingRow:
	_definition = Settings.definition_of(key)
	custom_minimum_size.y = _LEAST_HEIGHT
	add_theme_constant_override("separation", 32)
	var texts: VBoxContainer = VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_theme_constant_override("separation", 1)
	add_child(texts)
	_caption = UiStyle.label(_definition.label, 18)
	texts.add_child(_caption)
	if not _definition.hint.is_empty():
		var hint: Label = UiStyle.label(_definition.hint, 15, UiStyle.TEXT_MUTED)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		texts.add_child(hint)
	match _definition.kind:
		SettingDefinition.Kind.BOOL:
			_add_switch()
		SettingDefinition.Kind.CHOICE:
			_add_choices(control_width)
		_:
			_add_slider(control_width)
	Settings.changed.connect(_on_setting_changed)
	_show()
	return self


func _add_choices(width: float) -> void:
	_choices = Segments.create(_definition.choices)
	_choices.custom_minimum_size.x = width
	_choices.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_choices.chosen.connect(func(index: int) -> void: Settings.change(_definition.key, index))
	add_child(_choices)
	for button: Button in _choices.buttons:
		highlight(button, _caption)


func _add_slider(width: float) -> void:
	_slider = HSlider.new()
	_slider.min_value = _definition.minimum
	_slider.max_value = _definition.maximum
	_slider.step = _definition.step
	_slider.custom_minimum_size.x = width - _NUMBER_WIDTH - 32.0
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.value_changed.connect(_on_slider_moved)
	add_child(_slider)
	_number = UiStyle.label("", 18)
	_number.custom_minimum_size.x = _NUMBER_WIDTH
	_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(_number)
	highlight(_slider, _caption)


func _on_slider_moved(value: float) -> void:
	if _definition.kind == SettingDefinition.Kind.INT:
		Settings.change(_definition.key, roundi(value))
	else:
		Settings.change(_definition.key, value)


func _add_switch() -> void:
	_switch = ToggleSwitch.new()
	_switch.toggled.connect(func(value: bool) -> void: Settings.change(_definition.key, value))
	add_child(_switch)
	highlight(_switch, _caption)


## Mit Gamepad oder Pfeiltasten zeigt die Beschriftung, welche Zeile gerade dran ist.
static func highlight(control: Control, caption: Label) -> void:
	control.focus_entered.connect(
		func() -> void: caption.add_theme_color_override("font_color", UiStyle.ACCENT)
	)
	control.focus_exited.connect(
		func() -> void: caption.add_theme_color_override("font_color", UiStyle.TEXT)
	)


func focus_target() -> Control:
	if _switch != null:
		return _switch
	if _choices != null:
		return _choices.buttons[Settings.get_int(_definition.key)]
	return _slider


func _on_setting_changed(key: StringName, _value: Variant) -> void:
	if key == _definition.key:
		_show()


func _show() -> void:
	if _switch != null:
		_switch.show_state(Settings.get_bool(_definition.key))
		return
	if _choices != null:
		_choices.select(Settings.get_int(_definition.key))
		return
	if _definition.kind == SettingDefinition.Kind.INT:
		_slider.set_value_no_signal(Settings.get_int(_definition.key))
	else:
		_slider.set_value_no_signal(Settings.get_float(_definition.key))
	_number.text = _value_text(_slider.value)


func _value_text(value: float) -> String:
	if _definition.unit == "%":
		return "%d %%" % roundi(value * 100.0)
	if _definition.kind == SettingDefinition.Kind.INT and value == 0.0:
		return "aus"
	if _definition.step >= 1.0:
		return "%d %s" % [roundi(value), _definition.unit]
	return ("%.*f %s" % [step_decimals(_definition.step), value, _definition.unit]).replace(".", ",")
