class_name FrameGraph
extends Control
## Zeichnet den Verlauf der Bildzeiten mit einer Hilfslinie bei 60 FPS.

const _FULL_SCALE_MS: float = 33.4
const _TARGET_MS: float = 16.67

var _values: PackedFloat32Array = []


func show_values(values: PackedFloat32Array) -> void:
	_values = values
	queue_redraw()


func _draw() -> void:
	var target_y: float = size.y * (1.0 - _TARGET_MS / _FULL_SCALE_MS)
	draw_line(Vector2(0.0, target_y), Vector2(size.x, target_y), Color(1.0, 1.0, 1.0, 0.18))
	if _values.size() < 2:
		return
	var points: PackedVector2Array = []
	for index: int in _values.size():
		var level: float = minf(_values[index] / _FULL_SCALE_MS, 1.0)
		points.append(Vector2(size.x * index / (_values.size() - 1.0), size.y * (1.0 - level)))
	draw_polyline(points, UiStyle.ACCENT, 1.5, true)
