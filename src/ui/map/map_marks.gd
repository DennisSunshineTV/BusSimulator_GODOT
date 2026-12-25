class_name MapMarks
extends Control
## Zeichnet Ortsnamen, Haltestellen und den Bus über eine Karte.

const _VILLAGE_SIZE: int = 17
const _STOP_SIZE: int = 15
## So nah am Rand entfallen Marken.
const _INSET: float = 8.0

var view: MapView

var _taken: Array[Rect2] = []


func _init(p_view: MapView) -> void:
	view = p_view
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	_taken.clear()
	var places: PackedVector2Array = _stop_places()
	for place: Vector2 in places:
		_taken.append(Rect2(place - Vector2.ONE * 8.0, Vector2.ONE * 16.0))
	if view.shows_names:
		_draw_source()
		_draw_villages()
	_draw_stops(places)
	if view.shows_names:
		_draw_stop_names(places)
	if view.has_bus:
		_draw_bus()


func _stop_places() -> PackedVector2Array:
	var result: PackedVector2Array = []
	for stop: LineStop in view.stops:
		result.append(view.to_view(Vector2(stop.kerb.x, stop.kerb.z)))
	return result


func _is_inside(place: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).grow(-_INSET).has_point(place)


func _draw_stops(places: PackedVector2Array) -> void:
	for index: int in places.size():
		if not _is_inside(places[index]):
			continue
		var is_next: bool = index == view.next_stop
		var is_end: bool = view.route != null and (index == 0 or index == places.size() - 1)
		var radius: float = 8.0 if is_next else 6.0 if is_end else 4.6
		draw_circle(places[index], radius + 1.6, UiStyle.BACKGROUND, true, -1.0, true)
		draw_circle(places[index], radius, Color.WHITE, true, -1.0, true)
		if is_next or is_end:
			draw_circle(places[index], radius - 3.0, view.route_color, true, -1.0, true)


## Die Nennung der Kartendaten verlangt deren Lizenz.
func _draw_source() -> void:
	const LETTERS: int = 12
	const TEXT: String = "© OpenStreetMap-Mitwirkende"
	var extent: Vector2 = Vector2(UiStyle.width_of(TEXT, LETTERS), UiStyle.height_of(LETTERS))
	_write(TEXT, Rect2(size - extent - Vector2(14.0, 8.0), extent), LETTERS, Color(UiStyle.TEXT, 0.45))


func _draw_villages() -> void:
	var map: MapData = MapData.shared()
	for index: int in map.village_names.size():
		var text: String = map.village_names[index]
		var middle: Vector2 = view.to_view(map.village_places[index])
		var extent: Vector2 = Vector2(UiStyle.width_of(text, _VILLAGE_SIZE), UiStyle.height_of(_VILLAGE_SIZE))
		for shift: float in [0.0, 26.0, -26.0, 48.0, -48.0] as Array[float]:
			var area: Rect2 = Rect2(middle - extent * 0.5 + Vector2(0.0, shift), extent)
			if _is_free(area):
				_write(text, area, _VILLAGE_SIZE, Color(0.7, 0.76, 0.84, 0.85))
				break


## Beschriftet die hervorgehobene und die letzte Haltestelle zuerst, danach alle, für die Platz
## bleibt.
func _draw_stop_names(places: PackedVector2Array) -> void:
	var order: Array[int] = []
	order.assign(range(places.size()))
	for index: int in [places.size() - 1, view.next_stop] as Array[int]:
		if index > 0:
			order.erase(index)
			order.push_front(index)
	for index: int in order:
		var text: String = view.stops[index].name
		var extent: Vector2 = Vector2(UiStyle.width_of(text, _STOP_SIZE), UiStyle.height_of(_STOP_SIZE))
		var half: Vector2 = extent * 0.5
		for side: Vector2 in [
			Vector2(half.x + 13.0, 0.0), Vector2(-half.x - 13.0, 0.0), Vector2(0.0, -half.y - 11.0),
			Vector2(0.0, half.y + 11.0), Vector2(half.x + 8.0, -half.y - 6.0), Vector2(half.x + 8.0, half.y + 6.0),
			Vector2(-half.x - 8.0, -half.y - 6.0), Vector2(-half.x - 8.0, half.y + 6.0),
		] as Array[Vector2]:
			var area: Rect2 = Rect2(places[index] + side - half, extent)
			if _is_free(area):
				_write(text, area, _STOP_SIZE, UiStyle.TEXT)
				break


func _is_free(area: Rect2) -> bool:
	if not Rect2(Vector2.ZERO, size).grow(-_INSET).encloses(area):
		return false
	for other: Rect2 in _taken:
		if other.intersects(area):
			return false
	return true


func _write(text: String, area: Rect2, letters: int, color: Color) -> void:
	_taken.append(area.grow(2.0))
	var line: TextLine = TextLine.new()
	line.add_string(text, UiStyle.font(), letters)
	line.draw_outline(get_canvas_item(), area.position, 7, Color(UiStyle.BACKGROUND, 0.85))
	line.draw(get_canvas_item(), area.position, color)


## Pfeil in Fahrtrichtung.
func _draw_bus() -> void:
	var arrow: PackedVector2Array = [
		Vector2(0.0, -13.0), Vector2(9.0, 10.0), Vector2(0.0, 5.5), Vector2(-9.0, 10.0),
	]
	var place: Transform2D = Transform2D(
		Vector2.UP.angle_to(view.bus_heading) + view.turn, view.to_view(view.bus_place)
	)
	var outline: PackedVector2Array = place * arrow
	draw_colored_polygon(outline, Color.WHITE)
	outline.append(outline[0])
	outline.append(outline[1])
	draw_polyline(outline, UiStyle.BACKGROUND, 2.5, true)
