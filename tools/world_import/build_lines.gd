extends Node
## Erzeugt nur das Liniennetz neu, ohne die Welt neu zu importieren.
##
## Aufruf: [code]godot --headless --path . res://tools/world_import/build_lines.tscn[/code]


func _ready() -> void:
	var world: WorldData = load(WorldData.PATH)
	get_tree().quit(0 if LineBuilder.save(world) == OK else 1)
