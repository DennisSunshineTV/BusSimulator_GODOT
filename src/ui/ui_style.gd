class_name UiStyle
extends RefCounted
## Farben, Schriften und Formen der Oberfläche, damit alle Ansichten einheitlich wirken.

enum Weight { LIGHT, REGULAR, STRONG }

const BACKGROUND: Color = Color(0.043, 0.051, 0.063)
const PANEL: Color = Color(0.043, 0.051, 0.063, 0.78)
## Flächen und Trennlinien auf Tafeln.
const SURFACE: Color = Color(1.0, 1.0, 1.0, 0.06)
const DIVIDER: Color = Color(1.0, 1.0, 1.0, 0.1)
const TEXT: Color = Color(0.93, 0.94, 0.96)
const TEXT_MUTED: Color = Color(0.61, 0.65, 0.7)
const ACCENT: Color = Color(0.95, 0.71, 0.2)
## Schrift auf hellen Flächen wie dem Hauptknopf.
const INK: Color = Color(0.07, 0.06, 0.03)
const GOOD: Color = Color(0.4, 0.8, 0.5)
const BAD: Color = Color(0.95, 0.38, 0.33)
## Abstand der Tafeln zum Bildrand.
const EDGE: float = 28.0

const _EMBOLDEN: PackedFloat32Array = [-0.75, -0.2, 0.25]
const _LINE_COLORS: Dictionary[String, Color] = {
	"350": Color(0.95, 0.71, 0.2),
	"340": Color(0.3, 0.6, 0.96),
	"302": Color(0.36, 0.76, 0.45),
	"356": Color(0.93, 0.38, 0.36),
	"301": Color(0.68, 0.5, 0.95),
	"331": Color(0.2, 0.75, 0.76),
	"332": Color(0.98, 0.55, 0.24),
	"330": Color(0.92, 0.47, 0.72),
	"300": Color(0.6, 0.8, 0.3),
	"30": Color(0.45, 0.72, 0.95),
	"14": Color(0.8, 0.62, 0.45),
	"357": Color(0.76, 0.72, 0.35),
}
const _FROST: Shader = preload("res://src/ui/widgets/frost.gdshader")

static var _fonts: Dictionary[Weight, FontVariation] = {}


## Farbe einer Linie auf Karte und Schildern.
static func line_color(line: String) -> Color:
	var known: Color = _LINE_COLORS.get(line, ACCENT)
	return known


## Grün für pünktlich, Gelb für zu früh oder etwas spät, Rot für deutlich verspätet.
static func delay_color(minutes: float) -> Color:
	const LATE: float = 3.5
	if absf(minutes) < 0.5:
		return GOOD
	return BAD if minutes >= LATE else ACCENT


## Lesbare Schriftfarbe auf einer Fläche.
static func ink_on(color: Color) -> Color:
	return INK if color.get_luminance() > 0.36 else Color.WHITE


## Die eingebaute Schrift in einer Strichstärke, mit gleich breiten Ziffern gegen zitternde Zahlen.
static func font(weight: Weight = Weight.REGULAR) -> FontVariation:
	if weight not in _fonts:
		var variation: FontVariation = FontVariation.new()
		variation.base_font = ThemeDB.fallback_font
		variation.variation_embolden = _EMBOLDEN[weight]
		variation.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
		_fonts[weight] = variation
	return _fonts[weight]


static func flat(color: Color, radius: int = 0, margin: float = 0.0) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(margin)
	return box


## Knöpfe und Auswahlfelder der Menüs. Abwandlungen: [code]Primary[/code] für die wichtigste
## Handlung, [code]Segment[/code] für Umschalter, [code]Card[/code] und [code]Tile[/code] für
## Auswahlkarten und Kacheln, [code]Row[/code] für Listen, [code]Quiet[/code] und
## [code]Icon[/code] für Nebensachen.
static func theme() -> Theme:
	var result: Theme = Theme.new()
	result.default_font = font()
	result.default_font_size = 18
	for type: StringName in [&"Button", &"OptionButton"] as Array[StringName]:
		_style_button(result, type, SURFACE, Color(1.0, 1.0, 1.0, 0.13), Color(1.0, 1.0, 1.0, 0.2), TEXT)
	_style_variations(result)
	_style_sliders(result)
	result.set_stylebox(&"panel", &"PopupMenu", flat(Color(0.075, 0.088, 0.106), 8, 8.0))
	result.set_stylebox(&"hover", &"PopupMenu", flat(Color(1.0, 1.0, 1.0, 0.12), 5))
	result.set_constant(&"v_separation", &"PopupMenu", 10)
	return result


static func _style_button(
	target: Theme, type: StringName, normal: Color, hover: Color, pressed: Color, text: Color
) -> void:
	target.set_stylebox(&"normal", type, _button_box(normal))
	target.set_stylebox(&"hover", type, _button_box(hover))
	target.set_stylebox(&"pressed", type, _button_box(pressed))
	target.set_stylebox(&"hover_pressed", type, _button_box(pressed.lightened(0.08)))
	target.set_stylebox(&"disabled", type, _button_box(Color(1.0, 1.0, 1.0, 0.03)))
	target.set_stylebox(&"focus", type, _focus_box())
	for state: StringName in [
		&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color", &"font_hover_pressed_color",
	] as Array[StringName]:
		target.set_color(state, type, text)
	target.set_color(&"font_disabled_color", type, Color(text, 0.35))


static func _style_variations(target: Theme) -> void:
	for type: StringName in [
		&"Primary", &"Segment", &"Quiet", &"Icon", &"Card", &"Tile", &"Row",
	] as Array[StringName]:
		target.set_type_variation(type, &"Button")
	_style_button(target, &"Primary", ACCENT, ACCENT.lightened(0.15), ACCENT.darkened(0.12), INK)
	target.set_font(&"font", &"Primary", font(Weight.STRONG))
	var clear: Color = Color(1.0, 1.0, 1.0, 0.0)
	for type: StringName in [&"Quiet", &"Icon"] as Array[StringName]:
		_style_button(target, type, clear, Color(1.0, 1.0, 1.0, 0.09), Color(1.0, 1.0, 1.0, 0.16), TEXT_MUTED)
		target.set_color(&"font_hover_color", type, TEXT)
		target.set_color(&"font_focus_color", type, TEXT)
	for state: StringName in [&"normal", &"hover", &"pressed"] as Array[StringName]:
		target.get_stylebox(state, &"Icon").content_margin_left = 46.0
	_style_button(target, &"Segment", clear, Color(1.0, 1.0, 1.0, 0.08), Color(1.0, 1.0, 1.0, 0.17), TEXT_MUTED)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"] as Array[StringName]:
		target.get_stylebox(state, &"Segment").content_margin_left = 8.0
		target.get_stylebox(state, &"Segment").content_margin_right = 8.0
	for state: StringName in [
		&"font_pressed_color", &"font_hover_color", &"font_hover_pressed_color"
	] as Array[StringName]:
		target.set_color(state, &"Segment", TEXT)
	for type: StringName in [&"Card", &"Tile", &"Row"] as Array[StringName]:
		_style_button(
			target, type, SURFACE if type != &"Row" else clear, Color(1.0, 1.0, 1.0, 0.11), Color(1.0, 1.0, 1.0, 0.2), TEXT
		)
		for state: StringName in [&"pressed", &"hover_pressed"] as Array[StringName]:
			target.set_stylebox(state, type, _chosen_box(type != &"Tile"))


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


static func _button_box(color: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = flat(color, 8)
	box.content_margin_left = 18.0
	box.content_margin_right = 18.0
	box.content_margin_top = 11.0
	box.content_margin_bottom = 11.0
	return box


## Gewählte Karte mit Balken am linken Rand, gewählte Kachel mit Balken unten.
static func _chosen_box(is_card: bool) -> StyleBoxFlat:
	var box: StyleBoxFlat = _button_box(Color(ACCENT, 0.16))
	box.border_color = ACCENT
	if is_card:
		box.border_width_left = 4
	else:
		box.border_width_bottom = 4
	return box


static func _focus_box() -> StyleBoxFlat:
	var box: StyleBoxFlat = _button_box(Color(0.0, 0.0, 0.0, 0.0))
	box.border_color = ACCENT
	box.set_border_width_all(2)
	return box


static func label(
	text: String, size: int, color: Color = TEXT, weight: Weight = Weight.REGULAR
) -> Label:
	var node: Label = Label.new()
	node.text = text
	node.add_theme_font_override("font", font(weight))
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	return node


## Tafel aus Milchglas für Menüs; sie verwischt, was dahinter liegt.
static func frost(panel: PanelContainer, radius: int, margin: float) -> void:
	panel.add_theme_stylebox_override("panel", flat(BACKGROUND, radius, margin))
	var glass: ShaderMaterial = ShaderMaterial.new()
	glass.shader = _FROST
	panel.material = glass


## Feine Kante am rechten Rand, die nebeneinanderliegende Tafeln trennt.
static func add_right_edge(panel: PanelContainer) -> void:
	var box: StyleBoxFlat = panel.get_theme_stylebox("panel")
	box.border_width_right = 1
	box.border_color = BACKGROUND.lightened(0.16)


## Schreibt eine Zeile mit der Oberkante bei [param place]; zu lange Texte enden mit Punkten.
static func write(
	canvas: CanvasItem, text: String, place: Vector2, width: float, size: int, color: Color = TEXT,
	weight: Weight = Weight.REGULAR, alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> void:
	var line: TextLine = TextLine.new()
	line.add_string(text, font(weight), size)
	line.width = width
	line.alignment = alignment
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.draw(canvas.get_canvas_item(), place, color)


static func width_of(text: String, size: int, weight: Weight = Weight.REGULAR) -> float:
	return font(weight).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x


## Zeilenhöhe einer Schriftgröße.
static func height_of(size: int) -> float:
	return font().get_height(size)
