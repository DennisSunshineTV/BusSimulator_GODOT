class_name UiStyle
extends RefCounted
## Farben und Formen der Oberfläche, damit alle Ansichten einheitlich wirken.

const BACKGROUND: Color = Color(0.043, 0.051, 0.063)
const PANEL: Color = Color(0.043, 0.051, 0.063, 0.78)
const TEXT: Color = Color(0.93, 0.94, 0.96)
const TEXT_MUTED: Color = Color(0.61, 0.65, 0.7)
const ACCENT: Color = Color(0.95, 0.71, 0.2)
const GOOD: Color = Color(0.4, 0.8, 0.5)
const BAD: Color = Color(0.95, 0.38, 0.33)


static func flat(color: Color, radius: int = 0, margin: float = 0.0) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(margin)
	return box


## Knöpfe und Auswahlfelder der Menüs.
static func theme() -> Theme:
	var result: Theme = Theme.new()
	result.default_font_size = 18
	for type: StringName in [&"Button", &"OptionButton"] as Array[StringName]:
		result.set_stylebox(&"normal", type, _button_box(Color(1.0, 1.0, 1.0, 0.06)))
		result.set_stylebox(&"hover", type, _button_box(Color(1.0, 1.0, 1.0, 0.13)))
		result.set_stylebox(&"pressed", type, _button_box(Color(1.0, 1.0, 1.0, 0.2)))
		result.set_stylebox(&"disabled", type, _button_box(Color(1.0, 1.0, 1.0, 0.03)))
		var focus: StyleBoxFlat = _button_box(Color(0.0, 0.0, 0.0, 0.0))
		focus.border_color = ACCENT
		focus.set_border_width_all(2)
		result.set_stylebox(&"focus", type, focus)
		result.set_color(&"font_color", type, TEXT)
		result.set_color(&"font_hover_color", type, TEXT)
		result.set_color(&"font_pressed_color", type, TEXT)
		result.set_color(&"font_focus_color", type, TEXT)
	_style_sliders(result)
	result.set_stylebox(&"panel", &"PopupMenu", flat(Color(0.075, 0.088, 0.106), 6, 8.0))
	result.set_stylebox(&"hover", &"PopupMenu", flat(Color(1.0, 1.0, 1.0, 0.12), 4))
	result.set_constant(&"v_separation", &"PopupMenu", 10)
	return result


static func _style_sliders(target: Theme) -> void:
	var track: StyleBoxFlat = flat(Color(1.0, 1.0, 1.0, 0.14), 3)
	track.content_margin_top = 3.0
	track.content_margin_bottom = 3.0
	var filled: StyleBoxFlat = flat(Color(ACCENT, 0.75), 3)
	filled.content_margin_top = 3.0
	filled.content_margin_bottom = 3.0
	target.set_stylebox(&"slider", &"HSlider", track)
	target.set_stylebox(&"grabber_area", &"HSlider", filled)
	target.set_stylebox(&"grabber_area_highlight", &"HSlider", filled)
	target.set_stylebox(&"scroll", &"VScrollBar", flat(Color(1.0, 1.0, 1.0, 0.05), 4, 4.0))
	for state: StringName in [&"grabber", &"grabber_highlight", &"grabber_pressed"] as Array[StringName]:
		target.set_stylebox(state, &"VScrollBar", flat(Color(1.0, 1.0, 1.0, 0.25), 4, 4.0))
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"] as Array[StringName]:
		target.set_stylebox(state, &"CheckButton", StyleBoxEmpty.new())


## Hervorgehobener Knopf für die wichtigste Handlung.
static func make_primary(button: Button) -> void:
	button.add_theme_stylebox_override("normal", _button_box(ACCENT))
	button.add_theme_stylebox_override("hover", _button_box(ACCENT.lightened(0.15)))
	button.add_theme_stylebox_override("pressed", _button_box(ACCENT.darkened(0.12)))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, Color(0.07, 0.06, 0.03))


static func _button_box(color: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = flat(color, 6)
	box.content_margin_left = 18.0
	box.content_margin_right = 18.0
	box.content_margin_top = 11.0
	box.content_margin_bottom = 11.0
	return box


static func label(text: String, size: int, color: Color = TEXT) -> Label:
	var node: Label = Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	return node
