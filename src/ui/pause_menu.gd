class_name PauseMenu
extends CanvasLayer
## Hält das Spiel an und bietet die Rückkehr ins Hauptmenü.

signal resumed
signal reset_requested
signal menu_requested

var _first: Button


func _init() -> void:
	name = "PauseMenu"
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _ready() -> void:
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.02, 0.025, 0.03, 0.62)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.theme = UiStyle.theme()
	add_child(shade)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.flat(UiStyle.PANEL, 12, 32.0))
	center.add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size.x = 320.0
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	column.add_child(UiStyle.label("Pause", 32))
	_first = _add_button(column, "Weiterfahren", close)
	UiStyle.make_primary(_first)
	_add_button(column, "Bus auf die Straße stellen", _on_reset)
	_add_button(column, "Hauptmenü", _on_menu)
	_add_button(column, "Beenden", func() -> void: get_tree().quit())


func _add_button(column: VBoxContainer, text: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.pressed.connect(action)
	column.add_child(button)
	return button


func open() -> void:
	visible = true
	get_tree().paused = true
	_first.grab_focus()


func close() -> void:
	visible = false
	get_tree().paused = false
	resumed.emit()


func _on_reset() -> void:
	close()
	reset_requested.emit()


func _on_menu() -> void:
	visible = false
	get_tree().paused = false
	menu_requested.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(InputActions.PAUSE):
		close()
		get_viewport().set_input_as_handled()
