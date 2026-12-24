class_name SettingRow
extends VBoxContainer
## Bedienelement für eine Einstellung, erzeugt aus ihrer [SettingDefinition].

const _CONTROL_WIDTH: float = 320.0

var _definition: SettingDefinition
var _caption: Label
var _number: Label
var _slider: HSlider
var _switch: CheckButton


func setup(key: StringName) -> SettingRow:
	_definition = Settings.definition_of(key)
	add_theme_constant_override("separation", 2)
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 16)
	add_child(line)
	_caption = UiStyle.label(_definition.label, 18)
	_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(_caption)
	if _definition.kind == SettingDefinition.Kind.BOOL:
		_add_switch(line)
	else:
		_add_slider(line)
	if not _definition.hint.is_empty():
		var hint: Label = UiStyle.label(_definition.hint, 15, UiStyle.TEXT_MUTED)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(hint)
	Settings.changed.connect(_on_setting_changed)
	_show()
	return self


func _add_slider(line: HBoxContainer) -> void:
	_slider = HSlider.new()
	_slider.min_value = _definition.minimum
	_slider.max_value = _definition.maximum
	_slider.step = _definition.step
	_slider.custom_minimum_size.x = _CONTROL_WIDTH
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.value_changed.connect(
		func(value: float) -> void: Settings.change(_definition.key, value)
	)
	line.add_child(_slider)
	_number = UiStyle.label("", 18)
	_number.custom_minimum_size.x = 76.0
	_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(_number)
	_highlight(_slider)


func _add_switch(line: HBoxContainer) -> void:
	_switch = CheckButton.new()
	_switch.toggled.connect(func(value: bool) -> void: Settings.change(_definition.key, value))
	line.add_child(_switch)
	_highlight(_switch)


## Mit Gamepad oder Pfeiltasten zeigt die Beschriftung, welche Zeile gerade dran ist.
func _highlight(control: Control) -> void:
	control.focus_entered.connect(
		func() -> void: _caption.add_theme_color_override("font_color", UiStyle.ACCENT)
	)
	control.focus_exited.connect(
		func() -> void: _caption.add_theme_color_override("font_color", UiStyle.TEXT)
	)


func focus_target() -> Control:
	if _switch != null:
		return _switch
	return _slider


func _on_setting_changed(key: StringName, _value: Variant) -> void:
	if key == _definition.key:
		_show()


func _show() -> void:
	if _switch != null:
		_switch.set_pressed_no_signal(Settings.get_bool(_definition.key))
		return
	var value: float = Settings.get_float(_definition.key)
	_slider.set_value_no_signal(value)
	if _definition.unit == "%":
		_number.text = "%d %%" % roundi(value * 100.0)
	else:
		_number.text = ("%.2f %s" % [value, _definition.unit]).replace(".", ",")
