class_name TripCard
extends PanelContainer
## Fahrt nach Fahrplan: Ziel, nächste Halte, Verspätung und Fahrgäste.

const _WIDTH: float = 440.0
const _ROWS: int = 3
const _SECONDS: float = 0.2

var _duty: LineDuty
var _badge: LineBadge = LineBadge.create("", 32.0)
var _target: Label
var _clock: Label
var _stops: StopList = StopList.new()
var _count: Label
var _wish: PanelContainer = PanelContainer.new()
var _delay: Label
var _age: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiStyle.flat(UiStyle.PANEL, 14, 18.0))
	custom_minimum_size.x = _WIDTH
	visible = false


func _ready() -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	add_child(column)
	var top: HBoxContainer = _add_line(column)
	top.add_child(_badge)
	_target = UiStyle.label("", 20, UiStyle.TEXT, UiStyle.Weight.STRONG)
	_target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_target.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(_target)
	_clock = UiStyle.label("", 20, UiStyle.TEXT_MUTED)
	top.add_child(_clock)
	_add_divider(column)
	_stops.is_open_above = true
	column.add_child(_stops)
	_add_divider(column)
	var bottom: HBoxContainer = _add_line(column)
	bottom.custom_minimum_size.y = 30.0
	bottom.add_child(Glyph.create(Glyph.Kind.PERSON, 22.0, UiStyle.TEXT_MUTED))
	_count = UiStyle.label("", 17)
	bottom.add_child(_count)
	_wish.add_theme_stylebox_override("panel", _wish_box())
	_wish.add_child(UiStyle.label("WAGEN HÄLT", 15, Color.WHITE, UiStyle.Weight.STRONG))
	_wish.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	bottom.add_child(_wish)
	_delay = UiStyle.label("", 17, UiStyle.TEXT, UiStyle.Weight.STRONG)
	_delay.custom_minimum_size.x = 104.0
	_delay.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bottom.add_child(_delay)


static func _wish_box() -> StyleBoxFlat:
	var box: StyleBoxFlat = UiStyle.flat(Color(0.78, 0.13, 0.13), 6)
	box.content_margin_left = 12.0
	box.content_margin_right = 12.0
	box.content_margin_top = 4.0
	box.content_margin_bottom = 4.0
	return box


static func _add_line(column: VBoxContainer) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	column.add_child(line)
	return line


static func _add_divider(column: VBoxContainer) -> void:
	var divider: ColorRect = ColorRect.new()
	divider.color = UiStyle.DIVIDER
	divider.custom_minimum_size.y = 1.0
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(divider)


func show_duty(duty: LineDuty) -> void:
	_duty = duty
	visible = duty != null
	_age = _SECONDS


func _process(delta: float) -> void:
	_age += delta
	if _duty == null or _age < _SECONDS or not is_visible_in_tree():
		return
	_age = 0.0
	refresh()


func refresh() -> void:
	var service: LineService = _duty.service
	_badge.line = _duty.trip.route.line
	_target.text = _duty.trip.route.destination
	_clock.text = Timetable.clock_text(LineService.now())
	_stops.color = UiStyle.line_color(_duty.trip.route.line)
	var last: int = mini(service.next + _ROWS, _duty.trip.route.stops.size())
	var rows: Array[StopList.Row] = StopList.rows_of(_duty.trip, service.next).slice(service.next, last)
	rows[0].is_big = true
	rows[0].title = service.next_stop().name
	if service.phase == LineService.Phase.DRIVING:
		rows[0].state = StopList.State.AHEAD
	var status: Array = _status(service)
	rows[0].note = "%s   ·   %s" % [service.next_stop().village, status[0]]
	rows[0].note_color = status[1]
	_stops.is_open_above = service.next > 0
	_stops.is_open_below = last < _duty.trip.route.stops.size()
	_stops.show_rows(rows)
	_count.text = str(service.demand.aboard())
	# Der Platz bleibt frei, damit nichts springt.
	_wish.modulate.a = 1.0 if service.bus.equipment.is_stop_wanted else 0.0
	var delay: float = service.delay()
	if service.phase != LineService.Phase.DRIVING:
		delay = maxf(delay, 0.0)
	_delay.text = Timetable.delay_text(delay)
	_delay.add_theme_color_override("font_color", UiStyle.delay_color(delay))


## Was am nächsten Halt ansteht, mit Farbe.
func _status(service: LineService) -> Array:
	if service.is_off_route():
		return ["Abseits der Linie", UiStyle.BAD]
	if service.phase == LineService.Phase.DRIVING:
		var distance: String = distance_text(service.distance_to_stop())
		if service.is_stop_needed():
			return [distance, UiStyle.TEXT_MUTED]
		return [distance + "   ·   kein Halt nötig", UiStyle.TEXT_MUTED]
	if service.phase == LineService.Phase.FINISHED:
		return ["Fahrt beendet", UiStyle.GOOD]
	if not service.report.records[service.next].was_served():
		return ["%d warten" % service.demand.waiting_at(service.next).size(), UiStyle.TEXT_MUTED]
	if not service.is_exchange_done:
		return [_exchange_text(), UiStyle.ACCENT]
	var left: float = _duty.trip.planned(service.next) - LineService.now()
	if left > 0.0 and left < 720.0 and not service.trip.is_last(service.next):
		var seconds: int = ceili(left * 60.0)
		return ["Abfahrt in %d:%02d" % [floori(seconds / 60.0), seconds % 60], UiStyle.TEXT_MUTED]
	return ["Bereit zur Abfahrt", UiStyle.GOOD]


func _exchange_text() -> String:
	var parts: PackedStringArray = []
	if _duty.passengers.count_leaving() > 0:
		parts.append("%d steigen aus" % _duty.passengers.count_leaving())
	if _duty.passengers.count_boarding() > 0:
		parts.append("%d steigen ein" % _duty.passengers.count_boarding())
	return "   ·   ".join(parts) if not parts.is_empty() else "Fahrgastwechsel"


static func distance_text(meters: float) -> String:
	if meters < 0.0:
		return "am Halt"
	if meters < 1000.0:
		return "%d m" % (snappedi(roundi(meters), 10) if meters > 100.0 else roundi(meters))
	return ("%.1f km" % (meters / 1000.0)).replace(".", ",")
