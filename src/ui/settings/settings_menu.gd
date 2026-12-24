class_name ControlsMenu
extends CanvasLayer
## Steuerung einstellen: Belegung, Kennlinien von Lenkung und Pedalen, Blick.

signal closed

const _SIZE: Vector2 = Vector2(1240.0, 900.0)
const _DRIVING_PAGE: int = 1
const _TABS: PackedStringArray = ["Tastenbelegung", "Lenkung und Pedale", "Blick"]

var table: BindingTable = BindingTable.new()

var _pages: Array[Control] = []
var _focus: Array[Control] = []
var _tabs: Array[Button] = []
var _current: int = 0
var _device: Label


func _init() -> void:
	name = "ControlsMenu"
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _ready() -> void:
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.02, 0.025, 0.03, 0.75)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.theme = UiStyle.theme()
	add_child(shade)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = _SIZE
	panel.add_theme_stylebox_override("panel", UiStyle.flat(Color(UiStyle.PANEL, 0.97), 12, 32.0))
	center.add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	panel.add_child(column)
	_build_top(column)
	_pages = [table, _build_driving_page(), _build_look_page()]
	for page: Control in _pages:
		page.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(page)
	_focus.push_front(table.first_button())
	_build_bottom(column)
	Bindings.device_changed.connect(_show_device)
	_select(0)


func _build_top(column: VBoxContainer) -> void:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	column.add_child(line)
	var title: Label = UiStyle.label("Steuerung", 32)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(title)
	var group: ButtonGroup = ButtonGroup.new()
	for index: int in _TABS.size():
		var tab: Button = Button.new()
		tab.text = _TABS[index]
		tab.toggle_mode = true
		tab.button_group = group
		var chosen: StyleBoxFlat = UiStyle.flat(Color(UiStyle.ACCENT, 0.2), 6)
		chosen.set_content_margin_all(11.0)
		chosen.content_margin_left = 18.0
		chosen.content_margin_right = 18.0
		tab.add_theme_stylebox_override("pressed", chosen)
		tab.add_theme_stylebox_override("hover_pressed", chosen)
		tab.pressed.connect(_select.bind(index))
		line.add_child(tab)
		_tabs.append(tab)


func _build_bottom(column: VBoxContainer) -> void:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	column.add_child(line)
	var restore: Button = Button.new()
	restore.text = "Seite zurücksetzen"
	restore.pressed.connect(_restore)
	line.add_child(restore)
	_device = UiStyle.label("", 16, UiStyle.TEXT_MUTED)
	_device.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_device.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_device.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(_device)
	var done: Button = Button.new()
	done.text = "Fertig"
	UiStyle.make_primary(done)
	done.pressed.connect(close)
	line.add_child(done)


func _build_driving_page() -> Control:
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 26)
	_add_section(page, "Lenkung", SettingKeys.STEERING, ResponsePreview.steering())
	_add_section(page, "Gas und Bremse", SettingKeys.PEDALS, ResponsePreview.pedals())
	return page


func _build_look_page() -> Control:
	var page: VBoxContainer = VBoxContainer.new()
	_add_section(page, "Umsehen", SettingKeys.LOOK, null)
	return page


func _add_section(
	page: VBoxContainer, title: String, keys: Array[StringName], preview: ResponsePreview
) -> void:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 36)
	page.add_child(line)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 14)
	line.add_child(rows)
	rows.add_child(UiStyle.label(title, 17, UiStyle.ACCENT))
	var is_first: bool = page.get_child_count() == 1
	for key: StringName in keys:
		var row: SettingRow = SettingRow.new().setup(key)
		rows.add_child(row)
		if is_first and key == keys[0]:
			_focus.append(row.focus_target())
	if preview != null:
		preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(preview)


func open() -> void:
	visible = true
	_show_device()
	_select(0)


func close() -> void:
	table.cancel()
	visible = false
	closed.emit()


func show_page(index: int) -> void:
	_select(posmod(index, _pages.size()))


func _select(index: int) -> void:
	_current = index
	_tabs[index].button_pressed = true
	for number: int in _pages.size():
		_pages[number].visible = number == index
	if visible:
		_focus[index].grab_focus()


func _restore() -> void:
	match _current:
		0:
			Bindings.reset()
		1:
			Settings.reset(SettingKeys.STEERING + SettingKeys.PEDALS)
		2:
			Settings.reset(SettingKeys.LOOK)


func _show_device() -> void:
	var pad: String = Bindings.gamepad_name()
	if pad.is_empty() and not Input.get_connected_joypads().is_empty():
		pad = Input.get_joy_name(Input.get_connected_joypads()[0])
	_device.text = "Kein Gamepad verbunden" if pad.is_empty() else "Gamepad: %s" % pad


func _input(event: InputEvent) -> void:
	if not visible or table.is_capturing():
		return
	# Auf der Kennlinienseite probiert man den Stick aus; er darf dabei keinen Regler verstellen.
	if event is InputEventJoypadMotion and _current == _DRIVING_PAGE:
		get_viewport().set_input_as_handled()
		return
	var button: InputEventJoypadButton = event as InputEventJoypadButton
	if button == null or not button.pressed:
		return
	if button.button_index == JOY_BUTTON_LEFT_SHOULDER:
		show_page(_current - 1)
	elif button.button_index == JOY_BUTTON_RIGHT_SHOULDER:
		show_page(_current + 1)
	else:
		return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
