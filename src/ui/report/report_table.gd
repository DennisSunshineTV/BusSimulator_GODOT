class_name ReportTable
extends Control
## Halt für Halt: Plan, Abfahrt, Abweichung, Fahrgäste und Spalt zum Bordstein.

const _ROW: float = 38.0
const _HEAD: float = 30.0
const _LETTERS: int = 17
const _TEXT_X: float = 32.0
## Breite der Spalten von rechts: Spalt, Ausstieg, Einstieg, Abweichung, Ist, Plan.
const _COLUMNS: PackedFloat32Array = [84.0, 58.0, 58.0, 106.0, 70.0, 70.0]
const _CAPTIONS: PackedStringArray = ["Spalt", "aus", "ein", "", "Ist", "Plan"]

var _report: TripReport


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS


func show_report(report: TripReport) -> void:
	_report = report
	custom_minimum_size.y = _HEAD + report.records.size() * _ROW
	queue_redraw()


func _draw() -> void:
	if _report == null:
		return
	_draw_cells(_CAPTIONS, [], 0.0, 15, UiStyle.TEXT_MUTED)
	var color: Color = UiStyle.line_color(_report.trip.route.line)
	for index: int in _report.records.size():
		var record: TripReport.StopRecord = _report.records[index]
		var top: float = _HEAD + index * _ROW
		var middle: float = top + _ROW * 0.5
		if index > 0:
			draw_line(Vector2(11.0, middle - _ROW), Vector2(11.0, middle), color, 4.0)
		_draw_bead(Vector2(11.0, middle), color, record)
	for index: int in _report.records.size():
		_draw_record(_report.records[index], _HEAD + index * _ROW)


func _draw_bead(place: Vector2, color: Color, record: TripReport.StopRecord) -> void:
	draw_circle(place, 7.0, UiStyle.BAD if record.was_missed else color, true, -1.0, true)
	draw_circle(place, 4.0, UiStyle.BACKGROUND, true, -1.0, true)


func _draw_record(record: TripReport.StopRecord, top: float) -> void:
	var is_skipped: bool = not record.was_served()
	var muted: Color = UiStyle.TEXT_MUTED if is_skipped else UiStyle.TEXT
	var text_top: float = top + (_ROW - UiStyle.height_of(_LETTERS)) * 0.5
	var taken: float = 0.0
	for width: float in _COLUMNS:
		taken += width
	UiStyle.write(self, record.stop.full_name(), Vector2(_TEXT_X, text_top), size.x - _TEXT_X - taken, _LETTERS, muted)
	var was_reached: bool = not is_nan(record.actual)
	var delay: float = record.delay() if was_reached else 0.0
	var is_early_end: bool = record == _report.records[-1] and delay < 0.0
	var state: String = "verpasst" if record.was_missed else Timetable.delay_text(delay) if was_reached else ""
	var state_color: Color = UiStyle.BAD if record.was_missed else UiStyle.delay_color(0.0 if is_early_end else delay)
	_draw_cells(
		[
			"" if is_skipped else String.num(maxf(record.gap, 0.0) * 100.0, 0) + " cm",
			_count_text(record.alighted), _count_text(record.boarded), state,
			Timetable.clock_text(record.actual) if was_reached else "–", Timetable.clock_text(record.planned),
		],
		[UiStyle.TEXT_MUTED, muted, muted, state_color, muted, UiStyle.TEXT_MUTED], text_top, _LETTERS, muted
	)


static func _count_text(count: int) -> String:
	return str(count) if count > 0 else "·"


## Schreibt die Spalten rechtsbündig vom rechten Rand aus.
func _draw_cells(
	texts: PackedStringArray, colors: Array[Color], top: float, letters: int, usual: Color
) -> void:
	var right: float = size.x
	for index: int in texts.size():
		UiStyle.write(
			self, texts[index], Vector2(right - _COLUMNS[index], top), _COLUMNS[index], letters,
			colors[index] if not colors.is_empty() else usual, UiStyle.Weight.REGULAR, HORIZONTAL_ALIGNMENT_RIGHT
		)
		right -= _COLUMNS[index]
