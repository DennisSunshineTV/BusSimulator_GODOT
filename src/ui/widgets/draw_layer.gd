class_name DrawLayer
extends Control
## Teil einer Anzeige, der sich nur neu zeichnet, wenn sich sein Inhalt ändert. Jedes Neuzeichnen
## legt alle Formen auf der Grafikkarte neu an und wäre in jedem Bild zu teuer.

var _painter: Callable
var _state: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## [param painter] zeichnet auf die Ebene, die er als einzigen Wert erhält.
static func create(painter: Callable) -> DrawLayer:
	var layer: DrawLayer = DrawLayer.new()
	layer._painter = painter
	return layer


## Nennt alles, wovon das Bild abhängt, stetige Werte grob genug gerundet.
func show_state(state: Array) -> void:
	if state != _state:
		_state = state
		queue_redraw()


func _draw() -> void:
	if _painter.is_valid():
		_painter.call(self)
