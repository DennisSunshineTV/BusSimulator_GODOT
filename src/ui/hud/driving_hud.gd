class_name DrivingHud
extends CanvasLayer
## Schlanke Anzeige während der Fahrt: Tempo, Fahrstufe, Warnleuchten, Hinweise.

const _NOTICE_SECONDS: float = 2.6
const _LAMP_OFF: Color = Color(1.0, 1.0, 1.0, 0.16)

var _bus: Bus
var _speed: Label
var _gear: Label
var _lamps: Array[Label] = []
var _conditions: Label
var _notice: Label
var _notice_box: PanelContainer
var _notice_left: float = 0.0
var _hint: Label
var _help: PanelContainer
var _help_grid: GridContainer


func setup(bus: Bus) -> void:
	_bus = bus
	bus.equipment.notice.connect(show_notice)


func _ready() -> void:
	name = "DrivingHud"
	layer = 10
	_build_instruments()
	_build_notice()
	_build_help()
	Bindings.changed.connect(_fill_help)
	Bindings.device_changed.connect(_fill_help)


func _panel(margin: float) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.flat(UiStyle.PANEL, 10, margin))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	return panel


func _build_instruments() -> void:
	var panel: PanelContainer = _panel(16.0)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	column.add_child(top)
	_gear = UiStyle.label("N", 34, UiStyle.ACCENT)
	_gear.custom_minimum_size.x = 64.0
	top.add_child(_gear)
	_speed = UiStyle.label("0", 48)
	_speed.custom_minimum_size.x = 96.0
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(_speed)
	var unit: Label = UiStyle.label("km/h", 18, UiStyle.TEXT_MUTED)
	unit.size_flags_vertical = Control.SIZE_SHRINK_END
	top.add_child(unit)
	_conditions = UiStyle.label("", 16, UiStyle.TEXT_MUTED)
	column.add_child(_conditions)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	for caption: String in ["◀", "P", "HALT", "TÜR", "LICHT", "▶"]:
		var lamp: Label = UiStyle.label(caption, 16, _LAMP_OFF)
		row.add_child(lamp)
		_lamps.append(lamp)


func _build_notice() -> void:
	_notice_box = _panel(14.0)
	_notice_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 40)
	_notice_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notice = UiStyle.label("", 19)
	_notice_box.add_child(_notice)
	_notice_box.visible = false
	_hint = UiStyle.label("", 17, UiStyle.TEXT)
	_hint.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.7))
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 28)
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_hint)


func _build_help() -> void:
	_help = _panel(24.0)
	_help.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 28)
	_help.grow_vertical = Control.GROW_DIRECTION_BOTH
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	_help.add_child(column)
	column.add_child(UiStyle.label("Bedienung", 24))
	_help_grid = GridContainer.new()
	_help_grid.columns = 2
	_help_grid.add_theme_constant_override("h_separation", 26)
	_help_grid.add_theme_constant_override("v_separation", 5)
	column.add_child(_help_grid)
	_fill_help()
	_help.visible = false


func _fill_help() -> void:
	for old: Node in _help_grid.get_children():
		old.free()
	for entry: Array in help_entries():
		var actions: Array = entry[0]
		var keys: PackedStringArray = []
		for action: StringName in actions:
			keys.append(KeyLabel.of(action))
		var description: String = entry[1]
		_help_grid.add_child(UiStyle.label(" / ".join(keys), 16, UiStyle.ACCENT))
		_help_grid.add_child(UiStyle.label(description, 16))


## Aktionen und ihre Beschreibung in der Reihenfolge der Hilfe.
static func help_entries() -> Array[Array]:
	return [
		[[InputActions.THROTTLE, InputActions.BRAKE], "Gas / Bremse"],
		[[InputActions.STEER_LEFT, InputActions.STEER_RIGHT], "Lenken"],
		[
			[InputActions.GEAR_DRIVE, InputActions.GEAR_NEUTRAL, InputActions.GEAR_REVERSE],
			"Vorwärts / Neutral / Rückwärts",
		],
		[[InputActions.PARKING_BRAKE], "Feststellbremse"],
		[[InputActions.STOP_BRAKE], "Haltestellenbremse"],
		[[InputActions.INDICATOR_LEFT, InputActions.INDICATOR_RIGHT], "Blinker links / rechts"],
		[[InputActions.HAZARD], "Warnblinker"],
		[[InputActions.LOW_BEAM, InputActions.CABIN_LIGHT], "Abblendlicht / Innenlicht"],
		[[InputActions.WIPERS], "Scheibenwischer"],
		[[InputActions.DOORS[0], InputActions.DOORS[1], InputActions.DOORS[2]], "Einzelne Türen"],
		[[InputActions.ALL_DOORS], "Alle Türen"],
		[[InputActions.KNEEL], "Einstiegsseite absenken"],
		[[InputActions.SWITCH_VIEW], "Fahrersicht / Außensicht"],
		[[InputActions.RESET_BUS], "Bus auf die Straße stellen"],
		[[InputActions.PAUSE], "Pause"],
		[[InputActions.HELP], "Diese Hilfe"],
	]


func show_notice(text: String) -> void:
	_notice.text = text
	_notice_left = _NOTICE_SECONDS


func _unhandled_input(event: InputEvent) -> void:
	if InputActions.is_triggered(event, InputActions.HELP):
		_help.visible = not _help.visible


func _process(delta: float) -> void:
	if _bus == null:
		return
	_speed.text = str(roundi(_bus.speed_kmh()))
	_gear.text = _bus.powertrain.gear_label()
	_conditions.text = "%s Uhr   %d °C   %s" % [
		Atmosphere.clock_text(), roundi(Atmosphere.temperature()), Weather.NAMES[Atmosphere.kind],
	]
	var equipment: BusEquipment = _bus.equipment
	_light(0, equipment.is_left_lit(), UiStyle.GOOD)
	_light(1, _bus.controls.parking_brake, UiStyle.BAD)
	_light(2, _bus.is_held_at_stop, UiStyle.ACCENT)
	_light(3, not equipment.are_doors_closed(), UiStyle.BAD)
	_light(4, equipment.low_beam, UiStyle.GOOD)
	_light(5, equipment.is_right_lit(), UiStyle.GOOD)
	_notice_left -= delta
	_notice_box.visible = _notice_left > 0.0
	_notice_box.modulate.a = clampf(_notice_left * 3.0, 0.0, 1.0)
	_hint.text = _next_step()


func _light(index: int, is_lit: bool, color: Color) -> void:
	_lamps[index].add_theme_color_override("font_color", color if is_lit else _LAMP_OFF)


## Hilft beim Anfahren: nennt, was der Abfahrt noch im Weg steht.
func _next_step() -> String:
	if _help.visible or _bus.speed_kmh() > 3.0:
		return ""
	var help: String = "    %s  Hilfe" % KeyLabel.of(InputActions.HELP)
	if not _bus.equipment.are_doors_closed():
		return "%s  Türen schließen" % KeyLabel.of(InputActions.ALL_DOORS) + help
	if _bus.powertrain.selector == Powertrain.Selector.NEUTRAL:
		return "%s  Fahrstufe einlegen" % KeyLabel.of(InputActions.GEAR_DRIVE) + help
	if _bus.controls.parking_brake:
		return "%s  Feststellbremse lösen" % KeyLabel.of(InputActions.PARKING_BRAKE) + help
	if _bus.controls.stop_brake:
		return "%s  Haltestellenbremse lösen" % KeyLabel.of(InputActions.STOP_BRAKE) + help
	return "%s  Gas geben" % KeyLabel.of(InputActions.THROTTLE) + help
