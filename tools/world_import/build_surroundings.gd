extends Node
## Erzeugt nur das Umland neu, ohne die Welt neu zu importieren.
##
## Aufruf: [code]godot --headless --path . res://tools/world_import/build_surroundings.tscn[/code]


func _ready() -> void:
	var world: WorldData = load(WorldData.PATH)
	var projection: GeoProjection = GeoProjection.new(world.origin.x, world.origin.y)
	var dem: GeoTiff = GeoTiff.open("res://data/source/copernicus_dem.tif")
	var wide: OsmExtract = OsmExtract.load_directory(SurroundingsBuilder.SOURCE, projection)
	get_tree().quit(0 if SurroundingsBuilder.save(world, wide, dem, projection) == OK else 1)
