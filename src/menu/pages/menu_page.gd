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


func _add_caption(text: String) -> void:
	add_child(UiStyle.label(text, 16, UiStyle.TEXT_MUTED))
