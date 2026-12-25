class_name LineBadge
extends Control
## Liniennummer auf ihrer Farbe, wie auf dem Haltestellenschild.

var line: String:
	set(value):
		line = value
		_fit()
var height: float = 30.0


static func create(p_line: String, p_height: float) -> LineBadge:
	var badge: LineBadge = LineBadge.new()
	badge.height = p_height
	badge.line = p_line
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return badge


func _fit() -> void:
	custom_minimum_size = Vector2(width_for(line, height), height)
	queue_redraw()


func _draw() -> void:
	draw(self, line, Vector2.ZERO, height)


static func width_for(p_line: String, p_height: float) -> float:
	return UiStyle.width_of(p_line, _font_size(p_height), UiStyle.Weight.STRONG) + p_height * 0.62


static func _font_size(p_height: float) -> int:
	return roundi(p_height * 0.6)


## Zeichnet das Schild mit der linken oberen Ecke bei [param place] und gibt seine Breite zurück.
static func draw(canvas: CanvasItem, p_line: String, place: Vector2, p_height: float) -> float:
	var color: Color = UiStyle.line_color(p_line)
	var width: float = width_for(p_line, p_height)
	canvas.draw_style_box(UiStyle.flat(color, roundi(p_height * 0.26)), Rect2(place, Vector2(width, p_height)))
	var letters: int = _font_size(p_height)
	UiStyle.write(
		canvas, p_line, place + Vector2(0.0, (p_height - UiStyle.height_of(letters)) * 0.5), width, letters,
		UiStyle.ink_on(color), UiStyle.Weight.STRONG, HORIZONTAL_ALIGNMENT_CENTER
	)
	return width
