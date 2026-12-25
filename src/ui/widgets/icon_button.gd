class_name IconButton
extends Button
## Unauffälliger Knopf mit Symbol vor der Beschriftung.

const _SIDE: float = 22.0

var glyph: Glyph.Kind


static func create(p_text: String, p_glyph: Glyph.Kind) -> IconButton:
	var button: IconButton = IconButton.new()
	button.theme_type_variation = &"Icon"
	button.text = p_text
	button.glyph = p_glyph
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return button


func _draw() -> void:
	var color: Color = UiStyle.TEXT if is_hovered() or has_focus() else UiStyle.TEXT_MUTED
	Glyph.draw(self, glyph, Rect2(14.0, (size.y - _SIDE) * 0.5, _SIDE, _SIDE), color)
