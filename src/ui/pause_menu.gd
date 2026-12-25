class_name PauseMenu
extends CanvasLayer
## Hält das Spiel an: links weiterfahren, einstellen oder beenden, daneben Fahrt und Wetter.

signal resumed
signal reset_requested
signal restart_requested
signal menu_requested

const _SIDE_WIDTH: float = 510.0

var settings: SettingsMenu = SettingsMenu.new()

var _shade: ColorRect = ColorRect.new()
var _first: Button
var _restart: IconButton
var _settings_button: IconButton
var _line: HBoxContainer = HBoxContainer.new()
var _badge: LineBadge = LineBadge.create("", 28.0)
var _target: Label
var _trip: VBoxContainer = VBoxContainer.new()
var _stops: StopList = StopList.new()
var _sky: SkyPicker = SkyPicker.new()


func _init() -> void:
	name = "PauseMenu"
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _ready() -> void:
	_shade.color = Color(0.02, 0.025, 0.03, 0.45)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.theme = UiStyle.theme()
	add_child(_shade)
	var halves: HBoxContainer = HBoxContainer.new()
	halves.add_theme_constant_override("separation", 0)
	halves.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_shade.add_child(halves)
	_build_column(halves)
	_build_side(halves)
	add_child(settings)
	settings.closed.connect(func() -> void:
		_shade.visible = true
		_settings_button.grab_focus())


func _add_panel(halves: HBoxContainer, width: float) -> VBoxContainer:
	var panel: PanelContainer = PanelContainer.new()
	UiStyle.frost(panel, 0, 44.0)
	UiStyle.add_right_edge(panel)
	panel.custom_minimum_size.x = width
	halves.add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	return column


func _build_column(halves: HBoxContainer) -> void:
	var column: VBoxContainer = _add_panel(halves, MenuColumn.WIDTH)
	column.add_child(UiStyle.label("Pause", 46, UiStyle.TEXT, UiStyle.Weight.LIGHT))
	_line.add_theme_constant_override("separation", 12)
	column.add_child(_line)
	_line.add_child(_badge)
	_target = UiStyle.label("", 18, UiStyle.TEXT_MUTED)
	_line.add_child(_target)
	var gap: Control = Control.new()
	gap.custom_minimum_size.y = 26.0
	column.add_child(gap)
	_first = Button.new()
	_first.text = "Weiterfahren"
	_first.theme_type_variation = &"Primary"
	_first.custom_minimum_size.y = 58.0
	_first.pressed.connect(close)
	column.add_child(_first)
	_add_button(column, "Bus auf die Straße stellen", Glyph.Kind.WHEEL, _leave_with.bind(reset_requested))
	_restart = _add_button(column, "Fahrt neu beginnen", Glyph.Kind.RESET, _leave_with.bind(restart_requested))
	_settings_button = _add_button(column, "Einstellungen", Glyph.Kind.SETTINGS, _open_settings)
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	_add_button(column, "Hauptmenü", Glyph.Kind.BACK, _on_menu)
	_add_button(column, "Beenden", Glyph.Kind.EXIT, func() -> void: get_tree().quit())


func _build_side(halves: HBoxContainer) -> void:
	var column: VBoxContainer = _add_panel(halves, _SIDE_WIDTH)
	column.add_theme_constant_override("separation", 34)
	_trip.add_theme_constant_override("separation", 14)
	_trip.add_child(UiStyle.label("Fahrt", 28, UiStyle.TEXT, UiStyle.Weight.LIGHT))
	_trip.add_child(_stops)
	column.add_child(_trip)
	var weather: VBoxContainer = VBoxContainer.new()
	weather.add_theme_constant_override("separation", 14)
	weather.add_child(UiStyle.label("Wetter", 28, UiStyle.TEXT, UiStyle.Weight.LIGHT))
	weather.add_child(_sky)
	column.add_child(weather)


func _add_button(column: VBoxContainer, text: String, glyph: Glyph.Kind, action: Callable) -> IconButton:
	var button: IconButton = IconButton.create(text, glyph)
	button.custom_minimum_size.y = 50.0
	button.pressed.connect(action)
	column.add_child(button)
	return button


## Öffnet das Menü; [param duty] ist [code]null[/code] bei freier Fahrt.
func open(duty: LineDuty) -> void:
	visible = true
	get_tree().paused = true
	var is_line: bool = duty != null
	_badge.visible = is_line
	_restart.visible = is_line
	_trip.visible = is_line
	_target.text = duty.trip.route.destination if is_line else "Freie Fahrt"
	if is_line:
		_badge.line = duty.trip.route.line
		_stops.color = UiStyle.line_color(duty.trip.route.line)
		_stops.show_rows(StopList.rows_of(duty.trip, duty.service.next))
	_sky.show_clock(not is_line)
	_first.grab_focus()


func close() -> void:
	visible = false
	get_tree().paused = false
	resumed.emit()


func _leave_with(wish: Signal) -> void:
	close()
	wish.emit()


func _open_settings() -> void:
	_shade.visible = false
	settings.open()


func _on_menu() -> void:
	visible = false
	get_tree().paused = false
	menu_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or settings.visible:
		return
	if InputActions.is_triggered(event, InputActions.PAUSE) or event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
