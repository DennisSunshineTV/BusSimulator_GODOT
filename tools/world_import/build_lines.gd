extends Node
## Erzeugt nur Liniennetz und Karte neu, ohne die Welt neu zu importieren.
##
## Aufruf: [code]godot --headless --path . res://tools/world_import/build_lines.tscn[/code]


func _ready() -> void:
	var world: WorldData = load(WorldData.PATH)
	var projection: GeoProjection = GeoProjection.new(world.origin.x, world.origin.y)
	var detail: OsmExtract = OsmExtract.load_directory("res://data/source/osm", projection)
	var wide: OsmExtract = OsmExtract.load_directory(SurroundingsBuilder.SOURCE, projection)
	var is_done: bool = LineBuilder.save(world) == OK and MapBuilder.save(world, detail, wide) == OK
	get_tree().quit(0 if is_done else 1)
