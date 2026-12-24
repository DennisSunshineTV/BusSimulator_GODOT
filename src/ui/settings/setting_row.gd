class_name SettingRow
extends VBoxContainer
## Bedienelement für eine Einstellung, erzeugt aus ihrer [SettingDefinition].

const _CONTROL_WIDTH: float = 320.0

var _definition: SettingDefinition
var _caption: Label
var _number: Label
var _slider: HSlider
var _switch: CheckButton
var _options: OptionButton


func setup(key: StringName, control_width: float = _CONTROL_WIDTH) -> SettingRow:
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
	elif _definition.kind == SettingDefinition.Kind.CHOICE:
		_add_options(line, control_width)
	else:
		_add_slider(line, control_width)
	if not _definition.hint.is_empty():
		var hint: Label = UiStyle.label(_definition.hint, 15, UiStyle.TEXT_MUTED)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(hint)
	Settings.changed.connect(_on_setting_changed)
	_show()
	return self


func _add_options(line: HBoxContainer, width: float) -> void:
	_options = OptionButton.new()
	for choice: String in _definition.choices:
		_options.add_item(choice)
	_options.custom_minimum_size.x = width
	_options.item_selected.connect(
		func(index: int) -> void: Settings.change(_definition.key, index)
	)
	line.add_child(_options)
	highlight(_options, _caption)


func _add_slider(line: HBoxContainer, width: float) -> void:
	_slider = HSlider.new()
	_slider.min_value = _definition.minimum
	_slider.max_value = _definition.maximum
	_slider.step = _definition.step
	_slider.custom_minimum_size.x = width
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.value_changed.connect(
		func(value: float) -> void: Settings.change(_definition.key, value)
	)
	line.add_child(_slider)
	_number = UiStyle.label("", 18)
	_number.custom_minimum_size.x = 76.0
	_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(_number)
	highlight(_slider, _caption)


func _add_switch(line: HBoxContainer) -> void:
	_switch = CheckButton.new()
	_switch.toggled.connect(func(value: bool) -> void: Settings.change(_definition.key, value))
	line.add_child(_switch)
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
	if _options != null:
		return _options
	return _slider


func _on_setting_changed(key: StringName, _value: Variant) -> void:
	if key == _definition.key:
		_show()


func _show() -> void:
	if _switch != null:
		_switch.set_pressed_no_signal(Settings.get_bool(_definition.key))
		return
	if _options != null:
		_options.select(Settings.get_int(_definition.key))
		return
	var value: float = Settings.get_float(_definition.key)
	_slider.set_value_no_signal(value)
	if _definition.unit == "%":
		_number.text = "%d %%" % roundi(value * 100.0)
	else:
		_number.text = ("%.2f %s" % [value, _definition.unit]).replace(".", ",")
