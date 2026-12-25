class_name DrivingHud
extends CanvasLayer
## Anzeigen während der Fahrt. Jede Ecke hat eine Aufgabe: oben links die Fahrt, unten links die
## Karte, unten rechts das Tempo; dazwischen Meldungen, Haltehilfe und Hinweise.

var card: TripCard = TripCard.new()
var conditions: ConditionsTag = ConditionsTag.new()
var map: MiniMap = MiniMap.new()
var dial: SpeedDial = SpeedDial.new()
var assist: StopAssist = StopAssist.new()
var hints: HintBar = HintBar.new()
var notice: NoticePill = NoticePill.new()
var help: HelpPanel = HelpPanel.new()

var _root: Control = Control.new()
var _roads: RoadWatch
var _duty: LineDuty
var _service: LineService


func _init() -> void:
	name = "DrivingHud"
	layer = 10
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)


## Verbindet die Anzeigen mit dem Bus. [param duty] ist [code]null[/code] bei freier Fahrt.
func setup(bus: Bus, index: WorldIndex, duty: LineDuty) -> void:
	_roads = RoadWatch.create(bus, index)
	map.setup(bus)
	dial.setup(bus)
	hints.setup(bus)
	bus.equipment.notice.connect(show_notice)
	show_duty(duty)


func show_duty(duty: LineDuty) -> void:
	_duty = duty
	_service = null
	card.show_duty(duty)
	conditions.visible = duty == null
	_follow_service(duty.service if duty != null else null)


## Jede Fahrt bringt einen neuen Dienst mit.
func _follow_service(service: LineService) -> void:
	_service = service
	map.show_service(service)
	assist.show_service(service)
	hints.show_service(service)


func _ready() -> void:
	for corner: Control in [map, card, conditions, dial, assist, hints, help, notice] as Array[Control]:
		_root.add_child(corner)
	_pin(card, Control.PRESET_TOP_LEFT)
	_pin(conditions, Control.PRESET_TOP_LEFT)
	_pin(dial, Control.PRESET_BOTTOM_RIGHT)
	_pin(hints, Control.PRESET_CENTER_BOTTOM)
	_pin(assist, Control.PRESET_CENTER_BOTTOM)
	_pin(help, Control.PRESET_CENTER)
	get_viewport().size_changed.connect(_fit)
	Settings.changed.connect(_on_setting_changed)
	_fit()


## Hält ein Feld an seinem Rand, egal wie groß es wird.
static func _pin(control: Control, preset: Control.LayoutPreset) -> void:
	control.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, roundi(UiStyle.EDGE))
	if preset in [Control.PRESET_BOTTOM_RIGHT]:
		control.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	if preset in [Control.PRESET_CENTER_BOTTOM, Control.PRESET_CENTER]:
		control.grow_horizontal = Control.GROW_DIRECTION_BOTH
	if preset in [Control.PRESET_CENTER_BOTTOM, Control.PRESET_BOTTOM_RIGHT]:
		control.grow_vertical = Control.GROW_DIRECTION_BEGIN
	elif preset == Control.PRESET_CENTER:
		control.grow_vertical = Control.GROW_DIRECTION_BOTH


func _on_setting_changed(key: StringName, _value: Variant) -> void:
	if key in [SettingKeys.HUD_SCALE, SettingKeys.SHOW_MAP]:
		_fit()


func _fit() -> void:
	var stretch: float = Settings.get_float(SettingKeys.HUD_SCALE)
	_root.scale = Vector2.ONE * stretch
	_root.size = get_viewport().get_visible_rect().size / stretch
	map.visible = Settings.get_bool(SettingKeys.SHOW_MAP) or map.is_large


## Die Übersicht mit der ganzen Linie ersetzt so lange die Fahrtkarte.
func show_large_map(is_large: bool) -> void:
	map.is_large = is_large
	card.visible = _duty != null and not is_large
	_fit()


func show_notice(text: String) -> void:
	notice.show_text(text)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or event.is_echo():
		return
	if InputActions.is_triggered(event, InputActions.HELP):
		help.visible = not help.visible
	elif InputActions.is_triggered(event, InputActions.TOGGLE_MAP):
		show_large_map(not map.is_large)


func _process(delta: float) -> void:
	if _roads == null:
		return
	if _duty != null and _duty.service != _service:
		_follow_service(_duty.service)
	_roads.update(delta)
	map.street = _roads.street
	var is_on_line: bool = _service != null and not _service.is_off_route()
	dial.limit = roundi(_service.speed_limit) if is_on_line else _roads.limit
	# Die Haltehilfe rückt über die Hinweise.
	assist.offset_bottom = -UiStyle.EDGE - (hints.size.y + 14.0 if hints.visible else 0.0)
	assist.offset_top = assist.offset_bottom - StopAssist.EXTENT.y
