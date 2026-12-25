class_name ToggleSwitch
extends Button
## Schiebeschalter für Ein und Aus.

const _TRACK: Vector2 = Vector2(54.0, 30.0)
const _SECONDS: float = 0.12

## Lage des Knopfs von 0 (aus) bis 1 (ein).
var _share: float = 0.0


func _init() -> void:
	toggle_mode = true
	custom_minimum_size = _TRACK
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	toggled.connect(func(_is_on: bool) -> void: _slide())


## Stellt den Schalter ohne Meldung um.
func show_state(is_on: bool) -> void:
	if is_on != button_pressed:
		set_pressed_no_signal(is_on)
		_slide()


func _slide() -> void:
	var goal: float = 1.0 if button_pressed else 0.0
	if is_inside_tree():
		create_tween().tween_method(_set_share, _share, goal, _SECONDS)
	else:
		_set_share(goal)


func _set_share(share: float) -> void:
	_share = share
	queue_redraw()


func _draw() -> void:
	var track: StyleBoxFlat = UiStyle.flat(Color(1.0, 1.0, 1.0, 0.16).lerp(UiStyle.ACCENT, _share), 15)
	if has_focus():
		track.border_color = UiStyle.TEXT
		track.set_border_width_all(2)
	draw_style_box(track, Rect2(Vector2.ZERO, _TRACK))
	var knob: Vector2 = Vector2(lerpf(15.0, _TRACK.x - 15.0, _share), 15.0)
	draw_circle(knob, 10.5, UiStyle.TEXT.lerp(UiStyle.INK, _share), true, -1.0, true)
