class_name MenuPage
extends VBoxContainer
## Seite neben der Menüleiste. Unterklassen schreiben ihre Auswahl in [GameSession] oder die
## Einstellungen und melden sie mit [signal changed].

signal changed

## Breite der Seite.
var extent: float = 440.0


func _init(title: String, p_extent: float) -> void:
	extent = p_extent
	add_theme_constant_override("separation", 20)
	add_child(UiStyle.label(title, 32, UiStyle.TEXT, UiStyle.Weight.LIGHT))


## Zeigt die aktuelle Auswahl; wird beim Öffnen und nach jeder Änderung aufgerufen.
func refresh() -> void:
	pass


## Bedienelement, das beim Öffnen den Fokus bekommt.
func first_focus() -> Control:
	return null


## Am oberen und unteren Rand bleibt die Auswahl in der Seite, statt in die Leiste zu springen.
func _input(event: InputEvent) -> void:
	var side: int = -1
	if event.is_action_pressed(&"ui_down", true):
		side = SIDE_BOTTOM
	elif event.is_action_pressed(&"ui_up", true):
		side = SIDE_TOP
	var focused: Control = get_viewport().gui_get_focus_owner()
	if side < 0 or focused == null or not is_visible_in_tree() or not is_ancestor_of(focused):
		return
	var next: Control = focused.find_valid_focus_neighbor(side as Side)
	if next == null or not is_ancestor_of(next):
		get_viewport().set_input_as_handled()
