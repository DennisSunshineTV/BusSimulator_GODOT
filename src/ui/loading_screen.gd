class_name LoadingScreen
extends CanvasLayer
## Ladebildschirm mit Fortschrittsbalken und sanfter Ausblendung.

signal closed

const _FADE_SECONDS: float = 0.45
const _BAR_WIDTH: float = 520.0

var _root: ColorRect = ColorRect.new()
var _status: Label
var _bar: ProgressBar = ProgressBar.new()
var _tween: Tween


func _init() -> void:
	layer = 100


func _ready() -> void:
	_root.color = UiStyle.BACKGROUND
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	center.add_child(column)

	column.add_child(UiStyle.label("Bus-Simulator", 44))
	column.add_child(UiStyle.label("Ochtendung – Bassenheim", 20, UiStyle.TEXT_MUTED))

	_bar.custom_minimum_size = Vector2(_BAR_WIDTH, 4.0)
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.show_percentage = false
	_bar.add_theme_stylebox_override("background", UiStyle.flat(Color(1.0, 1.0, 1.0, 0.1), 2))
	_bar.add_theme_stylebox_override("fill", UiStyle.flat(UiStyle.ACCENT, 2))
	column.add_child(_bar)

	_status = UiStyle.label("", 16, UiStyle.TEXT_MUTED)
	column.add_child(_status)
	_add_attribution()
	visible = false


## Herkunft der Geodaten; ihre Nennung verlangen die Lizenzen.
func _add_attribution() -> void:
	var note: Label = UiStyle.label(WorldData.ATTRIBUTION, 13, UiStyle.TEXT_MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 28)
	note.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(note)


func open() -> void:
	if _tween != null:
		_tween.kill()
	_root.modulate.a = 1.0
	_status.add_theme_color_override("font_color", UiStyle.TEXT_MUTED)
	visible = true
	show_progress(0.0, "Wird geladen")


func show_progress(fraction: float, text: String) -> void:
	_bar.value = fraction
	_status.text = text


func show_error(text: String) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", UiStyle.BAD)


func close() -> void:
	_tween = create_tween()
	_tween.tween_property(_root, "modulate:a", 0.0, _FADE_SECONDS)
	_tween.tween_callback(_on_faded_out)


func _on_faded_out() -> void:
	hide()
	closed.emit()
