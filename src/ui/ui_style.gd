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


static func label(text: String, size: int, color: Color = TEXT) -> Label:
	var node: Label = Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	return node
