class_name LabelSpec
extends RefCounted
## Beschriftung eines Schilds; wird im Hauptthread zu einem [Label3D].

const _FONT_SIZE: int = 64
const _VISIBLE_DISTANCE: float = 110.0

var text: String
## Mitte der Schrift, z-Achse zeigt zum Betrachter.
var transform: Transform3D
## Schrifthöhe und größte Breite in Metern.
var height: float
var max_width: float
var color: Color


static func create(
	p_text: String, center: Vector3, basis: Basis, p_height: float, width: float,
	p_color: Color = Color(0.03, 0.03, 0.03)
) -> LabelSpec:
	var spec: LabelSpec = LabelSpec.new()
	spec.text = p_text
	spec.transform = Transform3D(basis, center)
	spec.height = p_height
	spec.max_width = width
	spec.color = p_color
	return spec


func instantiate() -> Label3D:
	var label: Label3D = Label3D.new()
	label.text = text
	label.transform = transform
	label.font_size = _FONT_SIZE
	label.outline_size = 0
	label.modulate = color
	label.shaded = true
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	label.visibility_range_end = _VISIBLE_DISTANCE
	# Großbuchstaben füllen rund 70 % der Schriftgröße.
	var scale_factor: float = height / (_FONT_SIZE * 0.7)
	var width: float = ThemeDB.fallback_font.get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _FONT_SIZE
	).x * scale_factor
	label.pixel_size = scale_factor * minf(1.0, max_width / maxf(width, 0.001))
	return label
