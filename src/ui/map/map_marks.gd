class_name MapMarks
extends DrawLayer
## Schreibt die Namen der Orte und Haltestellen über eine Karte.

const _PLACE_SIZE: int = 17
const _STOP_SIZE: int = 15
## So nah am Rand entfallen Marken.
const _INSET: float = 8.0

var view: MapView

var _taken: Array[Rect2] = []


func _init(p_view: MapView) -> void:
	super()
	view = p_view
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	if not view.shows_names or minf(size.x, size.y) <= _INSET * 2.0:
		return
	_taken.clear()
	var places: PackedVector2Array = _stop_places()
	for place: Vector2 in places:
		_taken.append(Rect2(place - Vector2.ONE * 8.0, Vector2.ONE * 16.0))
	_draw_source()
	_draw_places()
	_draw_stop_names(places)


func _stop_places() -> PackedVector2Array:
	var result: PackedVector2Array = []
	for stop: LineStop in view.stops:
		result.append(view.to_view(Vector2(stop.kerb.x, stop.kerb.z)))
	return result


## Die Nennung der Kartendaten verlangt deren Lizenz.
func _draw_source() -> void:
	const LETTERS: int = 12
	const TEXT: String = "© OpenStreetMap-Mitwirkende"
	var extent: Vector2 = Vector2(UiStyle.width_of(TEXT, LETTERS), UiStyle.height_of(LETTERS))
	_write(TEXT, Rect2(size - extent - Vector2(14.0, 8.0), extent), LETTERS, Color(UiStyle.TEXT, 0.45))


func _draw_places() -> void:
	var map: MapData = MapData.shared()
	for index: int in map.place_names.size():
		var text: String = map.place_names[index]
		var middle: Vector2 = view.to_view(map.place_centers[index])
		var extent: Vector2 = Vector2(UiStyle.width_of(text, _PLACE_SIZE), UiStyle.height_of(_PLACE_SIZE))
		for shift: float in [0.0, 26.0, -26.0, 48.0, -48.0] as Array[float]:
			var area: Rect2 = Rect2(middle - extent * 0.5 + Vector2(0.0, shift), extent)
			if _is_free(area):
				_write(text, area, _PLACE_SIZE, Color(0.7, 0.76, 0.84, 0.85))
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
