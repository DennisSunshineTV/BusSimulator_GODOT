class_name WalkHud
extends CanvasLayer
## Anzeigen zu Fuß: nächster Handgriff, Name des Geschäfts und die Blende beim Aus- und Einsteigen.

const _FADE_SECONDS: float = 0.22

var _root: Control = Control.new()
var _panel: PanelContainer = PanelContainer.new()
var _enter: KeyCap = KeyCap.create("Einsteigen", [InputActions.LEAVE_BUS])
var _notice: NoticePill = NoticePill.new()
var _blind: ColorRect = ColorRect.new()


func _init() -> void:
	name = "WalkHud"
	layer = 10
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", UiStyle.flat(UiStyle.PANEL, 12, 12.0))
	_blind.color = Color(0.0, 0.0, 0.0, 0.0)
	_blind.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blind.set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	_root.add_child(_panel)
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 28)
	_panel.add_child(line)
	line.add_child(_enter)
	line.add_child(KeyCap.create("Ansicht", [InputActions.SWITCH_VIEW]))
	line.add_child(KeyCap.create("Laufen", [InputActions.WALK_FAST]))
	_root.add_child(_notice)
	add_child(_blind)
	_panel.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, roundi(UiStyle.EDGE)
	)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	show_outside(false)


## [param is_out] blendet die Hinweise ein; die Blende gehört auch zum Einsteigen.
func show_outside(is_out: bool) -> void:
	_root.visible = is_out


func set_near_bus(is_near: bool) -> void:
	if _enter.visible != is_near:
		_enter.visible = is_near
		_panel.reset_size()
		_panel.set_anchors_and_offsets_preset(
			Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, roundi(UiStyle.EDGE)
		)


func show_notice(text: String) -> void:
	_notice.show_text(text)


## Blendet ab, ruft [param change] und blendet wieder auf.
func cover(change: Callable) -> void:
	var tween: Tween = create_tween()
	tween.tween_property(_blind, "color:a", 1.0, _FADE_SECONDS)
	tween.tween_callback(change)
	tween.tween_interval(0.08)
	tween.tween_property(_blind, "color:a", 0.0, _FADE_SECONDS)
