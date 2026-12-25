class_name PassengerScreen
extends Control
## Bild der Fahrgastbildschirme: Linie, Ziel, Uhr, die nächsten Haltestellen und „Wagen hält“.

const EXTENT: Vector2 = Vector2(960.0, 256.0)
const _MARGIN: float = 26.0
const _HEADER: float = 70.0
const _BACK: Color = Color(0.03, 0.055, 0.1)
const _BAND: Color = Color(0.055, 0.12, 0.23)
const _TRACK_Y: float = 192.0

var _line: String = ""
var _destination: String = ""
var _info: RouteInfo
var _is_stopping: bool = false
var _shown: int = 0


func _init() -> void:
	size = EXTENT


## Übernimmt den Zustand des Busses; meldet, ob sich das Bild geändert hat.
func show_state(equipment: BusEquipment) -> bool:
	_info = equipment.route_info
	_is_stopping = equipment.is_stop_wanted and _info != null
	return show_route(equipment.line, equipment.destination)


func show_route(line: String, destination: String) -> bool:
	_line = line
	_destination = destination
	var parts: Array = [line, destination, Atmosphere.clock_text(), _is_stopping]
	if _info != null:
		parts.append_array([_info.stops, _info.is_at_stop])
	var content: int = hash(parts)
	if content == _shown:
		return false
	_shown = content
	queue_redraw()
	return true


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, EXTENT), _BACK)
	draw_rect(Rect2(0.0, 0.0, EXTENT.x, _HEADER), _BAND)
	var left: float = _MARGIN
	if _line != "":
		var badge: Rect2 = Rect2(left, 14.0, 100.0, 42.0)
		draw_style_box(UiStyle.flat(UiStyle.line_color(_line), 8), badge)
		UiStyle.write(
			self, _line, badge.position + Vector2(0.0, 0.5 * (badge.size.y - UiStyle.height_of(30))), badge.size.x, 30,
			UiStyle.ink_on(UiStyle.line_color(_line)), UiStyle.Weight.STRONG, HORIZONTAL_ALIGNMENT_CENTER
		)
		left = badge.end.x + 20.0
	var top: float = 0.5 * (_HEADER - UiStyle.height_of(34))
	UiStyle.write(self, _destination, Vector2(left, top), EXTENT.x - left - 160.0, 34, Color.WHITE)
	UiStyle.write(
		self, Atmosphere.clock_text(), Vector2(EXTENT.x - 160.0, top), 160.0 - _MARGIN, 34, Color.WHITE,
		UiStyle.Weight.STRONG, HORIZONTAL_ALIGNMENT_RIGHT
	)
	if _info == null or _info.stops.is_empty():
		UiStyle.write(
			self, "Herzlich willkommen", Vector2(0.0, 132.0), EXTENT.x, 44, Color.WHITE, UiStyle.Weight.LIGHT,
			HORIZONTAL_ALIGNMENT_CENTER
		)
		return
	_draw_next_stop()
	_draw_track()


func _draw_next_stop() -> void:
	const BOX: Vector2 = Vector2(268.0, 66.0)
	var room: float = EXTENT.x - _MARGIN * 2.0
	if _is_stopping:
		var box: Rect2 = Rect2(EXTENT.x - _MARGIN - BOX.x, 88.0, BOX.x, BOX.y)
		draw_style_box(UiStyle.flat(Color(0.86, 0.07, 0.05), 8), box)
		UiStyle.write(
			self, "Wagen hält", box.position + Vector2(0.0, 0.5 * (BOX.y - UiStyle.height_of(36))), BOX.x, 36,
			Color.WHITE, UiStyle.Weight.STRONG, HORIZONTAL_ALIGNMENT_CENTER
		)
		room -= BOX.x + 24.0
	UiStyle.write(
		self, "Haltestelle" if _info.is_at_stop else "Nächster Halt", Vector2(_MARGIN, 80.0), room, 20,
		Color(0.6, 0.7, 0.85)
	)
	var letters: int = 46
	while letters > 26 and UiStyle.width_of(_info.stops[0], letters, UiStyle.Weight.STRONG) > room:
		letters -= 2
	UiStyle.write(
		self, _info.stops[0], Vector2(_MARGIN, 134.0 - 0.5 * UiStyle.height_of(letters)), room, letters, Color.WHITE,
		UiStyle.Weight.STRONG
	)


## Die folgenden Haltestellen als Perlenschnur.
func _draw_track() -> void:
	var color: Color = UiStyle.line_color(_line)
	var pitch: float = (EXTENT.x - _MARGIN * 2.0) / (RouteInfo.SHOWN - 1)
	var last: float = _MARGIN + 8.0 + (_info.stops.size() - 2) * pitch
	if _info.stops.size() < 2:
		UiStyle.write(self, "Endstation, bitte alle aussteigen", Vector2(_MARGIN, 196.0), 700.0, 26, Color(0.75, 0.82, 0.92))
		return
	var end: float = last if _info.stops.size() < RouteInfo.SHOWN else EXTENT.x
	draw_line(Vector2(_MARGIN + 8.0, _TRACK_Y), Vector2(end, _TRACK_Y), color, 6.0)
	for index: int in range(1, _info.stops.size()):
		var x: float = _MARGIN + 8.0 + (index - 1) * pitch
		draw_circle(Vector2(x, _TRACK_Y), 9.0, color, true, -1.0, true)
		draw_circle(Vector2(x, _TRACK_Y), 5.0, _BACK, true, -1.0, true)
		UiStyle.write(self, _info.stops[index], Vector2(x - 8.0, 210.0), pitch - 16.0, 24, Color(0.86, 0.9, 0.96))
