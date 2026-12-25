extends Node
## Erzeugt nur Liniennetz und Karte neu, ohne die Welt neu zu importieren.
##
## Aufruf: [code]godot --headless --path . res://tools/world_import/build_lines.tscn[/code]


func _ready() -> void:
	var world: WorldData = load(WorldData.PATH)
	var is_done: bool = LineBuilder.save(world) == OK and MapBuilder.save(world) == OK
	get_tree().quit(0 if is_done else 1)
