class_name ReportScreen
extends CanvasLayer
## Auswertung nach der letzten Haltestelle, mit den Möglichkeiten für die nächste Fahrt.

signal trip_requested(trip: Trip)
signal free_drive_requested
signal menu_requested

const _EXTENT: Vector2 = Vector2(1360.0, 800.0)
const _LEFT_WIDTH: float = 400.0
## Zeit zum Wenden, bevor die Rückfahrt beginnt.
const _TURN_MINUTES: float = 3.0
const _FADE_SECONDS: float = 0.35

var _shade: ColorRect = ColorRect.new()
var _content: VBoxContainer = VBoxContainer.new()


func _init() -> void:
	name = "ReportScreen"
	layer = 40
	visible = false


func _ready() -> void:
	_shade.color = Color(0.02, 0.025, 0.03, 0.35)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.theme = UiStyle.theme()
	add_child(_shade)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	UiStyle.frost(panel, 18, 40.0)
	panel.custom_minimum_size = _EXTENT
	center.add_child(panel)
	_content.add_theme_constant_override("separation", 26)
	panel.add_child(_content)


func open(report: TripReport) -> void:
	for old: Node in _content.get_children():
		old.free()
	_add_header(report)
	var halves: HBoxContainer = HBoxContainer.new()
	halves.add_theme_constant_override("separation", 56)
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_child(halves)
	_add_rating(halves, report)
	_add_table(halves, report)
	_add_buttons(report.trip)
	visible = true
	_shade.modulate.a = 0.0
	create_tween().tween_property(_shade, "modulate:a", 1.0, _FADE_SECONDS)


func _add_header(report: TripReport) -> void:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 16)
	_content.add_child(line)
	line.add_child(LineBadge.create(report.trip.route.line, 40.0))
	var target: Label = UiStyle.label(report.trip.route.destination, 30)
	target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(target)
	line.add_child(UiStyle.label(
		"%d Fahrgäste   ·   %s km   ·   ab %s" % [
			report.passengers, ("%.1f" % report.distance_km).replace(".", ","),
			Timetable.clock_text(report.trip.departure),
		], 18, UiStyle.TEXT_MUTED
	))


func _add_rating(halves: HBoxContainer, report: TripReport) -> void:
	const BAR_SECONDS: float = 0.8
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size.x = _LEFT_WIDTH
	column.add_theme_constant_override("separation", 14)
	halves.add_child(column)
	column.add_child(UiStyle.label(report.grade(), 46, UiStyle.TEXT, UiStyle.Weight.LIGHT))
	var stars: StarRow = StarRow.new()
	column.add_child(stars)
	stars.show_stars(report.stars(), _FADE_SECONDS)
	column.add_child(UiStyle.label("%d von 100 Punkten" % roundi(report.total()), 18, UiStyle.TEXT_MUTED))
	var gap: Control = Control.new()
	gap.custom_minimum_size.y = 14.0
	column.add_child(gap)
	for part: int in TripReport.Part.size():
		var bar: ScoreBar = ScoreBar.create(TripReport.PART_NAMES[part], report.score(part as TripReport.Part))
		column.add_child(bar)
		bar.fill(BAR_SECONDS, _FADE_SECONDS + part * 0.15)
	var remark: Label = UiStyle.label(remark_on(report), 16, UiStyle.TEXT_MUTED)
	remark.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(remark)


## Was unterwegs aufgefallen ist, in Worten.
static func remark_on(report: TripReport) -> String:
	const TEXTS: Dictionary[RideMonitor.Kind, String] = {
		RideMonitor.Kind.HARD_BRAKE: "stark gebremst",
		RideMonitor.Kind.HARD_START: "ruckartig angefahren",
		RideMonitor.Kind.FAST_CORNER: "zu schnell durch die Kurve",
		RideMonitor.Kind.SPEEDING: "zu schnell gefahren",
	}
	var parts: PackedStringArray = []
	for kind: RideMonitor.Kind in TEXTS:
		var count: int = report.events.get(kind, 0)
		if count > 0:
			parts.append("%d× %s" % [count, TEXTS[kind]])
	var missed: int = report.records.filter(
		func(record: TripReport.StopRecord) -> bool: return record.was_missed
	).size()
	if missed > 0:
		parts.append("%d× an Fahrgästen vorbeigefahren" % missed)
	return "Aufgefallen: %s." % ", ".join(parts) if not parts.is_empty() else "Eine ruhige Fahrt ohne Beanstandung."


func _add_table(halves: HBoxContainer, report: TripReport) -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	halves.add_child(scroll)
	var table: ReportTable = ReportTable.new()
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.show_report(report)
	scroll.add_child(table)


func _add_buttons(trip: Trip) -> void:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	_content.add_child(line)
	var back: Trip = return_trip(trip, LineService.now())
	var first: Button = null
	if back != null:
		first = _add_button(line, "Rückfahrt um %s" % back.planned_text(0), func() -> void: _choose(back))
	var again: Button = _add_button(line, "Fahrt wiederholen", func() -> void: _choose(trip))
	if first == null:
		first = again
	first.theme_type_variation = &"Primary"
	_add_button(line, "Frei weiterfahren", func() -> void:
		visible = false
		free_drive_requested.emit())
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(spacer)
	_add_button(line, "Hauptmenü", func() -> void:
		visible = false
		menu_requested.emit())
	first.grab_focus()


func _add_button(line: HBoxContainer, text: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.pressed.connect(action)
	line.add_child(button)
	return button


## Nächste Fahrt in der Gegenrichtung oder [code]null[/code].
static func return_trip(trip: Trip, now: float) -> Trip:
	var back: LineRoute = LineNetwork.shared().reverse_of(trip.route)
	return Trip.create(back, back.next_departure(now + _TURN_MINUTES)) if back != null else null


func _choose(trip: Trip) -> void:
	visible = false
	trip_requested.emit(trip)
