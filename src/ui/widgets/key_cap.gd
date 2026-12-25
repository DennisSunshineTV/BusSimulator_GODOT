class_name KeyCap
extends Control
## Taste oder Knopf mit Beschreibung daneben: „[F] Feststellbremse lösen“.

const _HEIGHT: float = 30.0
const _TEXT_SIZE: int = 17
const _KEY_SIZE: int = 15

var keys: PackedStringArray = []
var text: String = ""


static func create(p_text: String, actions: Array[StringName]) -> KeyCap:
	var cap: KeyCap = KeyCap.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.show_actions(p_text, actions)
	return cap


func show_actions(p_text: String, actions: Array[StringName]) -> void:
	var names: PackedStringArray = []
	for action: StringName in actions:
		names.append(KeyLabel.of(action))
	if p_text == text and names == keys:
		return
	text = p_text
	keys = names
	custom_minimum_size = Vector2(_keys_width() + UiStyle.width_of(text, _TEXT_SIZE) + 10.0, _HEIGHT)
	queue_redraw()


func _keys_width() -> float:
	var width: float = 0.0
	for key: String in keys:
		width += width_for(key) + 6.0
	return width


static func width_for(key: String) -> float:
	return maxf(UiStyle.width_of(key, _KEY_SIZE, UiStyle.Weight.STRONG) + 18.0, _HEIGHT)


func _draw() -> void:
	var x: float = 0.0
	for key: String in keys:
		x += draw_key(self, key, Vector2(x, 0.0)) + 6.0
	var top: float = (_HEIGHT - UiStyle.height_of(_TEXT_SIZE)) * 0.5
	UiStyle.write(self, text, Vector2(x + 6.0, top), size.x - x, _TEXT_SIZE)


## Zeichnet eine Taste und gibt ihre Breite zurück.
static func draw_key(canvas: CanvasItem, key: String, place: Vector2) -> float:
	var width: float = width_for(key)
	var cap: StyleBoxFlat = UiStyle.flat(Color(1.0, 1.0, 1.0, 0.13), 6)
	cap.border_color = Color(1.0, 1.0, 1.0, 0.3)
	cap.set_border_width_all(1)
	cap.border_width_bottom = 3
	canvas.draw_style_box(cap, Rect2(place, Vector2(width, _HEIGHT)))
	var top: float = (_HEIGHT - 2.0 - UiStyle.height_of(_KEY_SIZE)) * 0.5
	UiStyle.write(
		canvas, key, place + Vector2(0.0, top), width, _KEY_SIZE, UiStyle.TEXT, UiStyle.Weight.STRONG,
		HORIZONTAL_ALIGNMENT_CENTER
	)
	return width
