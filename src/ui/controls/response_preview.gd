class_name ResponsePreview
extends Control
## Zeichnet die Kennlinie einer Achse und zeigt live, was Stick und Tasten bewirken.

const _POINTS: int = 60
const _GRID: Color = Color(1.0, 1.0, 1.0, 0.09)
const _ZONE: Color = Color(1.0, 1.0, 1.0, 0.05)
const _DOT_RADIUS: float = 6.0

## Stellt den Filter nach den aktuellen Einstellungen ein.
var tune: Callable
## Je Punkt: Beschriftung, Farbe und Funktion, die Tasten (x) und Achse (y) liefert.
var inputs: Array[Dictionary] = []
## Lenkung reicht von -1 bis 1, Pedale von 0 bis 1.
var is_centered: bool = true

var _filter: AxisFilter = AxisFilter.new()
var _outputs: Array[AxisFilter] = []


static func steering() -> ResponsePreview:
	var preview: ResponsePreview = ResponsePreview.new()
	preview.tune = ControlTuning.apply_steering
	preview._add_input(
		"Lenkung", UiStyle.ACCENT,
		ControlTuning.read.bind(InputActions.STEER_LEFT, InputActions.STEER_RIGHT)
	)
	return preview


static func pedals() -> ResponsePreview:
	var preview: ResponsePreview = ResponsePreview.new()
	preview.is_centered = false
	preview.tune = ControlTuning.apply_pedal.bind(1.5)
	preview._add_input("Gas", UiStyle.GOOD, ControlTuning.read_one.bind(InputActions.THROTTLE))
	preview._add_input("Bremse", UiStyle.BAD, ControlTuning.read_one.bind(InputActions.BRAKE))
	return preview


func _init() -> void:
	custom_minimum_size = Vector2(270.0, 270.0)


func _add_input(label: String, color: Color, source: Callable) -> void:
	inputs.append({"label": label, "color": color, "source": source})
	_outputs.append(AxisFilter.new())


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	tune.call(_filter)
	for index: int in inputs.size():
		tune.call(_outputs[index])
		var values: Vector2 = _read(index)
		_outputs[index].update(values.x, values.y, delta)
	queue_redraw()


func _read(index: int) -> Vector2:
	var source: Callable = inputs[index]["source"]
	return source.call()


## Lage im Bild; Eingabe nach rechts, Wirkung nach oben.
func _place(raw: float, result: float) -> Vector2:
	var share: Vector2 = Vector2(raw, result)
	if is_centered:
		share = share * 0.5 + Vector2.ONE * 0.5
	return Vector2(share.x, 1.0 - share.y) * size


func _draw() -> void:
	draw_style_box(UiStyle.flat(Color(0.0, 0.0, 0.0, 0.28), 6), Rect2(Vector2.ZERO, size))
	for step: int in range(1, 4):
		var offset: Vector2 = size * step / 4.0
		draw_line(Vector2(offset.x, 0.0), Vector2(offset.x, size.y), _GRID)
		draw_line(Vector2(0.0, offset.y), Vector2(size.x, offset.y), _GRID)
	var low: float = -1.0 if is_centered else 0.0
	var zone: Vector2 = _place(-_filter.deadzone if is_centered else 0.0, 0.0)
	var zone_end: Vector2 = _place(_filter.deadzone, 0.0)
	draw_rect(Rect2(zone.x, 0.0, zone_end.x - zone.x, size.y), _ZONE)
	var curve: PackedVector2Array = []
	for step: int in _POINTS + 1:
		var raw: float = lerpf(low, 1.0, step / float(_POINTS))
		curve.append(_place(raw, _filter.shape(raw)))
	draw_polyline(curve, Color(UiStyle.TEXT, 0.75), 2.0, true)
	for index: int in inputs.size():
		_draw_input(index)


func _draw_input(index: int) -> void:
	var color: Color = inputs[index]["color"]
	var label: String = inputs[index]["label"]
	var values: Vector2 = _read(index)
	var result: float = _outputs[index].value()
	draw_circle(_place(values.y, _filter.shape(values.y)), _DOT_RADIUS, color, true, -1.0, true)
	# Balken am rechten Rand: was nach Glättung beim Bus ankommt.
	var x: float = size.x - 14.0 * (inputs.size() - index)
	draw_line(Vector2(x, _place(0.0, 0.0).y), Vector2(x, _place(0.0, result).y), color, 8.0)
	draw_string(
		ThemeDB.fallback_font, Vector2(12.0, 24.0 + 21.0 * index),
		"%s  %d %%" % [label, roundi(result * 100.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, color
	)
