class_name Segments
extends PanelContainer
## Umschalter mit nebeneinanderliegenden Möglichkeiten.

signal chosen(index: int)

var buttons: Array[Button] = []

var _line: HBoxContainer = HBoxContainer.new()


static func create(texts: PackedStringArray, current: int = 0) -> Segments:
	var segments: Segments = Segments.new()
	segments.add_theme_stylebox_override("panel", UiStyle.flat(UiStyle.SURFACE, 11, 4.0))
	segments._line.add_theme_constant_override("separation", 4)
	segments.add_child(segments._line)
	segments.show_texts(texts, current)
	return segments


## Ersetzt die Möglichkeiten, etwa die Fahrtrichtungen einer anderen Linie.
func show_texts(texts: PackedStringArray, current: int) -> void:
	for button: Button in buttons:
		button.free()
	buttons.clear()
	var group: ButtonGroup = ButtonGroup.new()
	for index: int in texts.size():
		var button: Button = Button.new()
		button.text = texts[index]
		button.theme_type_variation = &"Segment"
		button.toggle_mode = true
		button.button_group = group
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.button_pressed = index == current
		button.pressed.connect(chosen.emit.bind(index))
		_line.add_child(button)
		buttons.append(button)


func select(index: int) -> void:
	buttons[index].button_pressed = true
