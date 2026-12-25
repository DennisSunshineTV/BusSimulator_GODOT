class_name StopList
extends Control
## Haltestellen einer Fahrt als Perlschnur mit Zeiten.

enum State { PASSED, HERE, AHEAD }

const ROW_HEIGHT: float = 34.0
const _BIG_HEIGHT: float = 66.0
const _BEAD_X: float = 11.0
const _TEXT_X: float = 34.0
const _TIME_WIDTH: float = 62.0


class Row:
	extends RefCounted
	var title: String
	## Zweite Zeile einer großen Zeile.
	var note: String
	var note_color: Color = UiStyle.TEXT_MUTED
	var time: String
	var time_color: Color = UiStyle.TEXT_MUTED
	var state: State = State.AHEAD
	var is_big: bool = false

	func equals(other: Row) -> bool:
		return (
			title == other.title and note == other.note and note_color == other.note_color and time == other.time
			and time_color == other.time_color and state == other.state and is_big == other.is_big
		)


var rows: Array[Row] = []
var color: Color = UiStyle.ACCENT
## Ob die Linie über die erste und letzte Zeile hinausläuft.
var is_open_above: bool = false
var is_open_below: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Übernimmt neue Zeilen und zeichnet nur, wenn sich etwas geändert hat.
func show_rows(p_rows: Array[Row]) -> void:
	var is_unchanged: bool = p_rows.size() == rows.size()
	for index: int in p_rows.size():
		is_unchanged = is_unchanged and p_rows[index].equals(rows[index])
	if is_unchanged:
		return
	rows = p_rows
	var height: float = 0.0
	for row: Row in rows:
		height += _height_of(row)
	custom_minimum_size.y = height
	queue_redraw()


## Alle Halte einer Fahrt; [param here] ist der Halt, an oder vor dem der Bus gerade ist.
static func rows_of(trip: Trip, here: int = -1) -> Array[Row]:
	var result: Array[Row] = []
	for index: int in trip.route.stops.size():
		var row: Row = Row.new()
		row.title = trip.route.stops[index].full_name()
		row.time = trip.planned_text(index)
		row.state = State.PASSED if index < here else State.HERE if index == here else State.AHEAD
		result.append(row)
	return result


static func _height_of(row: Row) -> float:
	return _BIG_HEIGHT if row.is_big else ROW_HEIGHT


func _draw() -> void:
	var top: float = 0.0
	for index: int in rows.size():
		var row: Row = rows[index]
		var height: float = _height_of(row)
		var bead: Vector2 = Vector2(_BEAD_X, top + (20.0 if row.is_big else height * 0.5))
		_draw_string(index, row, bead, top, top + height)
		_draw_bead(row, bead)
		_draw_texts(row, top, height)
		top += height


## Linie durch die Perle; gefahrene Stücke sind blass, offene Enden verlaufen.
func _draw_string(index: int, row: Row, bead: Vector2, top: float, bottom: float) -> void:
	const WIDTH: float = 4.0
	var done: Color = Color(color, 0.28)
	var above: Color = done if row.state != State.AHEAD else color
	var below: Color = done if row.state == State.PASSED else color
	if index > 0 or is_open_above:
		var start: Color = above if index > 0 else Color(above, 0.0)
		_draw_fade(Vector2(bead.x, top), bead, start, above, WIDTH)
	if index < rows.size() - 1 or is_open_below:
		var end: Color = below if index < rows.size() - 1 else Color(below, 0.0)
		_draw_fade(bead, Vector2(bead.x, bottom), below, end, WIDTH)


func _draw_fade(from: Vector2, to: Vector2, start: Color, end: Color, width: float) -> void:
	var half: Vector2 = Vector2(width * 0.5, 0.0)
	draw_polygon([from - half, from + half, to + half, to - half], [start, start, end, end])


func _draw_bead(row: Row, bead: Vector2) -> void:
	var radius: float = 8.0 if row.is_big or row.state == State.HERE else 5.5
	var rim: Color = color.lerp(UiStyle.BACKGROUND, 0.6) if row.state == State.PASSED else color
	draw_circle(bead, radius, rim, true, -1.0, true)
	var core: Color = Color.WHITE if row.state == State.HERE else UiStyle.BACKGROUND
	draw_circle(bead, radius - 3.0, core, true, -1.0, true)


func _draw_texts(row: Row, top: float, height: float) -> void:
	var title_size: int = 22 if row.is_big else 17
	var title_color: Color = UiStyle.TEXT_MUTED if row.state == State.PASSED else UiStyle.TEXT
	var weight: UiStyle.Weight = UiStyle.Weight.STRONG if row.is_big or row.state == State.HERE else UiStyle.Weight.REGULAR
	var title_top: float = top + (4.0 if row.is_big else (height - UiStyle.height_of(title_size)) * 0.5)
	UiStyle.write(
		self, row.title, Vector2(_TEXT_X, title_top), size.x - _TEXT_X - _TIME_WIDTH - 8.0, title_size,
		title_color, weight
	)
	var time_top: float = top + (8.0 if row.is_big else (height - UiStyle.height_of(17)) * 0.5)
	UiStyle.write(
		self, row.time, Vector2(size.x - _TIME_WIDTH, time_top), _TIME_WIDTH, 17, row.time_color,
		UiStyle.Weight.REGULAR, HORIZONTAL_ALIGNMENT_RIGHT
	)
	if row.is_big:
		UiStyle.write(
			self, row.note, Vector2(_TEXT_X, top + 35.0), size.x - _TEXT_X, 16, row.note_color
		)
