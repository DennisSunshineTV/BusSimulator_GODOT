class_name NoticePill
extends PanelContainer
## Kurze Meldung oben in der Bildmitte; sie gleitet herein und verschwindet von selbst.

const _SECONDS: float = 2.8
const _SLIDE: float = 14.0

var _text: Label
var _left: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = UiStyle.flat(Color(UiStyle.BACKGROUND, 0.86), 12)
	box.content_margin_left = 24.0
	box.content_margin_right = 24.0
	box.content_margin_top = 12.0
	box.content_margin_bottom = 12.0
	box.border_color = UiStyle.ACCENT
	box.border_width_left = 4
	add_theme_stylebox_override("panel", box)
	_text = UiStyle.label("", 20)
	add_child(_text)
	visible = false


func show_text(text: String) -> void:
	_text.text = text
	_left = _SECONDS
	visible = true
	reset_size()


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	visible = _left > 0.0
	var shown: float = minf(clampf(_left * 3.0, 0.0, 1.0), clampf((_SECONDS - _left) * 6.0, 0.0, 1.0))
	modulate.a = shown
	position = Vector2((get_parent_area_size().x - size.x) * 0.5, 34.0 - _SLIDE * (1.0 - shown))
