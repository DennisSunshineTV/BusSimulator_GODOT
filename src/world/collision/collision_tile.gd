class_name CollisionTile
extends Node3D
## Hängt die Kollisionskörper einer Kachel nacheinander ein. Godot baut den Suchbaum
## einer Form beim Einhängen im Hauptthread; alle auf einmal gäben einen Ruckler.

## Noch nicht eingehängte Stücke.
var pending: Array[CollisionLayer.Piece] = []


func _process(_delta: float) -> void:
	_add_next()


## Hängt alles sofort ein, etwa hinter dem Ladebildschirm.
func flush() -> void:
	while not pending.is_empty():
		_add_next()


func _add_next() -> void:
	if pending.is_empty():
		set_process(false)
		return
	var piece: CollisionLayer.Piece = pending.pop_back()
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = piece.layer
	body.collision_mask = 0
	var node: CollisionShape3D = CollisionShape3D.new()
	node.shape = piece.shape
	body.add_child(node)
	add_child(body)
