class_name SettingsMenu
extends CanvasLayer
## Einstellungen für Haupt- und Pausenmenü: links die Seiten, rechts ihre Zeilen.

signal closed

enum Page { GRAPHICS, SOUND, INTERFACE, KEYS, DRIVING, LOOK }

const _EXTENT: Vector2 = Vector2(1500.0, 920.0)
const _SIDE_WIDTH: float = 290.0
const _TITLES: Dictionary[Page, String] = {
	Page.GRAPHICS: "Grafik",
	Page.SOUND: "Ton",
	Page.INTERFACE: "Anzeige",
	Page.KEYS: "Tastenbelegung",
	Page.DRIVING: "Lenkung und Pedale",
	Page.LOOK: "Umsehen",
}

var table: BindingTable = BindingTable.new()

var _pages: Dictionary[Page, Control] = {}
var _focus: Dictionary[Page, Callable] = {}
var _tabs: Dictionary[Page, RowButton] = {}
var _current: Page = Page.GRAPHICS
var _title: Label
var _device: Label


func _init() -> void:
	name = "SettingsMenu"
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _ready() -> void:
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.02, 0.025, 0.03, 0.4)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.theme = UiStyle.theme()
	add_child(shade)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = _EXTENT
	UiStyle.frost(panel, 18, 40.0)
	center.add_child(panel)
	var halves: HBoxContainer = HBoxContainer.new()
	halves.add_theme_constant_override("separation", 48)
	panel.add_child(halves)
	_build_side(halves)
	_build_pages(halves)
	Bindings.device_changed.connect(_show_device)
	show_page(Page.GRAPHICS)


func _build_side(halves: HBoxContainer) -> void:
	var side: VBoxContainer = VBoxContainer.new()
	side.custom_minimum_size.x = _SIDE_WIDTH
	side.add_theme_constant_override("separation", 6)
	halves.add_child(side)
	side.add_child(UiStyle.label("Einstellungen", 36, UiStyle.TEXT, UiStyle.Weight.LIGHT))
	var gap: Control = Control.new()
	gap.custom_minimum_size.y = 18.0
	side.add_child(gap)
	var group: ButtonGroup = ButtonGroup.new()
	for page: Page in _TITLES:
		var tab: RowButton = RowButton.create(_TITLES[page], "", group)
		tab.custom_minimum_size.y = 50.0
		tab.pressed.connect(show_page.bind(page))
		side.add_child(tab)
		_tabs[page] = tab
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(spacer)
	_device = UiStyle.label("", 15, UiStyle.TEXT_MUTED)
	_device.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_device)
	var restore: IconButton = IconButton.create("Seite zurücksetzen", Glyph.Kind.RESET)
	restore.pressed.connect(_restore)
	side.add_child(restore)
	var done: Button = Button.new()
	done.text = "Fertig"
	done.theme_type_variation = &"Primary"
	done.custom_minimum_size.y = 54.0
	done.pressed.connect(close)
	side.add_child(done)


func _build_pages(halves: HBoxContainer) -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 22)
	halves.add_child(column)
	_title = UiStyle.label("", 28, UiStyle.TEXT, UiStyle.Weight.LIGHT)
	column.add_child(_title)
	_add_page(column, Page.GRAPHICS, _create_rows(SettingKeys.GRAPHICS, Page.GRAPHICS))
	_add_page(column, Page.SOUND, _create_rows(SettingKeys.SOUND, Page.SOUND))
	_add_page(column, Page.INTERFACE, _create_rows(SettingKeys.INTERFACE, Page.INTERFACE))
	_add_page(column, Page.KEYS, table)
	_focus[Page.KEYS] = table.first_button
	_add_page(column, Page.DRIVING, _create_driving_page())
	_add_page(column, Page.LOOK, _create_rows(SettingKeys.LOOK, Page.LOOK))


func _add_page(column: VBoxContainer, page: Page, content: Control) -> void:
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(content)
	_pages[page] = content


func _create_rows(keys: Array[StringName], page: Page, width: float = 520.0) -> VBoxContainer:
	var rows: VBoxContainer = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 14)
	for key: StringName in keys:
		if key != keys[0]:
			var divider: ColorRect = ColorRect.new()
			divider.color = UiStyle.DIVIDER
			divider.custom_minimum_size.y = 1.0
			rows.add_child(divider)
		var row: SettingRow = SettingRow.new().setup(key, width)
		rows.add_child(row)
		if page not in _focus:
			_focus[page] = row.focus_target
	return rows


## Regler mit einer Kennlinie, die Stick und Tasten live zeigt.
func _create_driving_page() -> Control:
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	_add_response(page, "Lenkung", SettingKeys.STEERING, ResponsePreview.steering())
	_add_response(page, "Gas und Bremse", SettingKeys.PEDALS, ResponsePreview.pedals())
	return page


func _add_response(
	page: VBoxContainer, title: String, keys: Array[StringName], preview: ResponsePreview
) -> void:
	const NARROW: float = 330.0
	page.add_child(UiStyle.label(title, 17, UiStyle.ACCENT))
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 36)
	page.add_child(line)
	var rows: VBoxContainer = _create_rows(keys, Page.DRIVING, NARROW)
	rows.add_theme_constant_override("separation", 7)
	line.add_child(rows)
	preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(preview)


func open() -> void:
	visible = true
	_show_device()
	show_page(_current)


func close() -> void:
	table.cancel()
	visible = false
	closed.emit()


func show_page(page: Page) -> void:
	_current = page
	_title.text = _TITLES[page]
	_tabs[page].button_pressed = true
	for candidate: Page in _pages:
		_pages[candidate].visible = candidate == page
	if visible:
		(_focus[page].call() as Control).grab_focus()


func _turn_page(step: int) -> void:
	show_page(posmod(_current + step, Page.size()) as Page)


func _restore() -> void:
	match _current:
		Page.GRAPHICS:
			Settings.reset(SettingKeys.GRAPHICS)
		Page.SOUND:
			Settings.reset(SettingKeys.SOUND)
		Page.INTERFACE:
			Settings.reset(SettingKeys.INTERFACE)
		Page.KEYS:
			Bindings.reset()
		Page.DRIVING:
			Settings.reset(SettingKeys.STEERING + SettingKeys.PEDALS)
		Page.LOOK:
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
	if event is InputEventJoypadMotion and _current == Page.DRIVING:
		get_viewport().set_input_as_handled()
		return
	var button: InputEventJoypadButton = event as InputEventJoypadButton
	if button == null or not button.pressed:
		return
	if button.button_index == JOY_BUTTON_LEFT_SHOULDER:
		_turn_page(-1)
	elif button.button_index == JOY_BUTTON_RIGHT_SHOULDER:
		_turn_page(1)
	else:
		return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
