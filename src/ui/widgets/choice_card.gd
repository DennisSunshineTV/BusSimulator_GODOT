class_name ChoiceCard
extends Button
## Große Auswahlkarte: Überschrift, Wert mit Linienschild oder Symbol und eine Zeile Erklärung.

const HEIGHT: float = 98.0
const _PAD: float = 20.0

## Schild oder Symbol vor dem Wert; beides leer lässt nur den Text.
var line: String = ""
var glyph: int = -1
## Pfeil am rechten Rand, wenn die Karte eine Seite öffnet.
var has_arrow: bool = true

var _caption: String
var _title: String
var _detail: String


static func create(caption: String) -> ChoiceCard:
	var card: ChoiceCard = ChoiceCard.new()
	card._caption = caption
	card.theme_type_variation = &"Card"
	card.toggle_mode = true
	card.custom_minimum_size.y = HEIGHT
	card.clip_contents = true
	return card


func show_choice(p_title: String, p_detail: String) -> void:
	_title = p_title
	_detail = p_detail
	queue_redraw()



func _draw() -> void:
	const TITLE: int = 23
	var x: float = _PAD
	var top: float = 12.0
	if not _caption.is_empty():
		UiStyle.write(self, _caption, Vector2(x, top), size.x - 60.0, 14, UiStyle.TEXT_MUTED)
		top += 19.0
	if not line.is_empty():
		x += LineBadge.draw(self, line, Vector2(x, top + 3.0), 27.0) + 12.0
	elif glyph >= 0:
		Glyph.draw(self, glyph as Glyph.Kind, Rect2(x, top + 2.0, 28.0, 28.0), UiStyle.TEXT)
		x += 40.0
	UiStyle.write(self, _title, Vector2(x, top), size.x - x - 50.0, TITLE, UiStyle.TEXT)
	UiStyle.write(self, _detail, Vector2(_PAD, top + 35.0), size.x - _PAD - 50.0, 16, UiStyle.TEXT_MUTED)
	if not has_arrow:
		return
	var arrow: Color = UiStyle.ACCENT if button_pressed else UiStyle.TEXT_MUTED
	Glyph.draw(self, Glyph.Kind.NEXT, Rect2(size.x - 42.0, size.y * 0.5 - 11.0, 22.0, 22.0), arrow)
