class_name RowButton
extends Button
## Schmale Zeile einer Liste: links der Name, rechts eine blasse Ergänzung.

const HEIGHT: float = 42.0
const _DETAIL_SIZE: int = 15

var detail: String = ""


static func create(p_text: String, p_detail: String, group: ButtonGroup) -> RowButton:
	var row: RowButton = RowButton.new()
	row.theme_type_variation = &"Row"
	row.text = p_text
	row.detail = p_detail
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.toggle_mode = group != null
	row.button_group = group
	row.custom_minimum_size.y = HEIGHT
	row.clip_text = true
	return row


func _draw() -> void:
	var from: float = UiStyle.width_of(text, 18) + 40.0
	UiStyle.write(
		self, detail, Vector2(from, (size.y - UiStyle.height_of(_DETAIL_SIZE)) * 0.5), size.x - from - 14.0,
		_DETAIL_SIZE, UiStyle.TEXT_MUTED, UiStyle.Weight.REGULAR, HORIZONTAL_ALIGNMENT_RIGHT
	)
