class_name DeparturePage
extends MenuPage
## Abfahrten wie auf dem Aushang an der Haltestelle: eine Zeile je Stunde.

const _ROW_HEIGHT: float = 42.0

var _origin: Label
var _table: VBoxContainer = VBoxContainer.new()
var _buttons: Dictionary[int, Button] = {}
var _shown: LineRoute


func _init() -> void:
	super("Abfahrt", 500.0)
	_origin = UiStyle.label("", 17, UiStyle.TEXT_MUTED)
	add_child(_origin)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	_table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_table.add_theme_constant_override("separation", 4)
	scroll.add_child(_table)


func refresh() -> void:
	var trip: Trip = GameSession.trip()
	if trip.route != _shown:
		_shown = trip.route
		_origin.text = "ab %s" % trip.route.stops[0].full_name()
		_fill()
	_buttons[trip.departure].set_pressed_no_signal(true)


func _fill() -> void:
	for old: Node in _table.get_children():
		old.free()
	_buttons.clear()
	var group: ButtonGroup = ButtonGroup.new()
	var hour: int = -1
	var row: HBoxContainer = null
	for departure: int in _shown.departures:
		if floori(departure / 60.0) != hour:
			hour = floori(departure / 60.0)
			row = _add_row(hour)
		var button: Button = Button.new()
		button.text = "%02d" % (departure % 60)
		button.theme_type_variation = &"Tile"
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size = Vector2(66.0, _ROW_HEIGHT)
		button.pressed.connect(_choose.bind(departure))
		row.add_child(button)
		_buttons[departure] = button


func _add_row(hour: int) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var label: Label = UiStyle.label("%02d" % (hour % 24), 20, UiStyle.TEXT, UiStyle.Weight.STRONG)
	label.custom_minimum_size.x = 52.0
	row.add_child(label)
	_table.add_child(row)
	return row


func _choose(departure: int) -> void:
	GameSession.departure = departure
	changed.emit()


func first_focus() -> Control:
	return _buttons[GameSession.trip().departure]
