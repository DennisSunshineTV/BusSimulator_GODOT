class_name StarRow
extends Control
## Bis zu fünf Sterne; sie erscheinen nacheinander.

const _MOST: int = 5
const _EXTENT: float = 40.0
const _STEP: float = 48.0
const _SECONDS: float = 0.3

var _count: int = 0
var _shown: float = 0.0


func _init() -> void:
	custom_minimum_size = Vector2(_STEP * _MOST, _EXTENT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_stars(count: int, delay: float) -> void:
	_count = count
	_shown = 0.0
	create_tween().tween_method(_set_shown, 0.0, float(count), count * _SECONDS).set_delay(delay)


func _set_shown(shown: float) -> void:
	_shown = shown
	queue_redraw()


func _draw() -> void:
	for index: int in _MOST:
		var middle: Vector2 = Vector2(_EXTENT * 0.5 + index * _STEP, _EXTENT * 0.52)
		draw_colored_polygon(Glyph.star(middle, _EXTENT * 0.5), Color(1.0, 1.0, 1.0, 0.1))
		var share: float = clampf(_shown - index, 0.0, 1.0)
		if index < _count and share > 0.0:
			# Kurz größer als am Ende, damit jeder Stern aufspringt.
			var radius: float = _EXTENT * 0.5 * share * (1.0 + 0.5 * sin(share * PI))
			var outline: PackedVector2Array = Glyph.star(middle, radius)
			draw_colored_polygon(outline, UiStyle.ACCENT)
			outline.append(outline[0])
			draw_polyline(outline, UiStyle.ACCENT, 1.0, true)
