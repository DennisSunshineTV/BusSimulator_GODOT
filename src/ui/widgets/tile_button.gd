class_name TileButton
extends Button
## Kachel mit Symbol oder Linienschild und Beschriftung darunter.

var caption: String = ""
var glyph: int = -1
var line: String = ""


static func create(extent: Vector2, group: ButtonGroup) -> TileButton:
	var tile: TileButton = TileButton.new()
	tile.theme_type_variation = &"Tile"
	tile.toggle_mode = true
	tile.button_group = group
	tile.custom_minimum_size = extent
	return tile


func _draw() -> void:
	const LETTERS: int = 14
	const BADGE: float = 32.0
	if not line.is_empty():
		var width: float = LineBadge.width_for(line, BADGE)
		LineBadge.draw(self, line, Vector2(size.x - width, size.y - BADGE) * 0.5, BADGE)
		return
	var side: float = 36.0
	var top: float = (size.y - side - 24.0) * 0.5
	Glyph.draw(self, glyph as Glyph.Kind, Rect2((size.x - side) * 0.5, top, side, side), UiStyle.TEXT)
	UiStyle.write(
		self, caption, Vector2(4.0, top + side + 5.0), size.x - 8.0, LETTERS, UiStyle.TEXT_MUTED,
		UiStyle.Weight.REGULAR, HORIZONTAL_ALIGNMENT_CENTER
	)
