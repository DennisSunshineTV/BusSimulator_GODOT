class_name BusDisplay
extends SubViewport
## Textvorlage der Matrixanzeigen: links die Linie, rechts das Ziel.

const DOTS: Vector2i = Vector2i(160, 22)
const _LINE_WIDTH: float = 32.0

var _line: Label
var _target: Label


func _init() -> void:
	size = DOTS
	disable_3d = true
	transparent_bg = false
	render_target_update_mode = SubViewport.UPDATE_ONCE
	canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	var back: ColorRect = ColorRect.new()
	back.color = Color.BLACK
	back.size = DOTS
	add_child(back)
	_line = _label(20, 0.0, _LINE_WIDTH)
	_target = _label(17, _LINE_WIDTH + 2.0, DOTS.x - _LINE_WIDTH - 2.0)


func _label(font_size: int, x: float, width: float) -> Label:
	var label: Label = UiStyle.label("", font_size, Color.WHITE)
	label.position = Vector2(x, 0.0)
	label.size = Vector2(width, DOTS.y)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	add_child(label)
	return label


func show_text(line: String, target: String) -> void:
	_line.text = line
	_target.text = target
	# Lange Ziele kleiner setzen, bis sie in die Anzeige passen.
	var font: Font = ThemeDB.fallback_font
	var room: float = DOTS.x - _LINE_WIDTH - 4.0
	var font_size: int = 17
	while font_size > 9 and font.get_string_size(target, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > room:
		font_size -= 1
	_target.add_theme_font_size_override("font_size", font_size)
	render_target_update_mode = SubViewport.UPDATE_ONCE
