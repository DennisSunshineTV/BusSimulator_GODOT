class_name Outskirts
extends RefCounted
## Lädt Bäume und Häuser im Streifen rings um das Spielgebiet, sobald man sich dem Rand nähert.


## [param data] beschreibt den Streifen wie eine kleine Welt, [param inside] das Spielgebiet darin.
static func create_streamer(
	data: WorldData, index: WorldIndex, inside: Rect2, materials: WorldMaterials, library: VegetationLibrary
) -> WorldStreamer:
	var canopy: MergedLayer = MergedLayer.new(
		CanopyLayer.new(data, library.canopy_material, 12000.0), data.bounds(), 4
	)
	var trees: TreePlacer = TreePlacer.new(data, index, index.plots)
	var images: TreeLayer = TreeLayer.new(trees, library, TreeLayer.Stage.IMAGE)
	images.replaces = canopy
	var streamer: WorldStreamer = WorldStreamer.new()
	streamer.name = "Randstreifen"
	streamer.setup(data.bounds(), [
		canopy, images,
		TreeLayer.new(trees, library, TreeLayer.Stage.REDUCED),
		TreeLayer.new(trees, library, TreeLayer.Stage.FULL),
		BuildingLayer.new(data, index, materials, false, 3500.0),
		BuildingLayer.new(data, index, materials, true, 260.0),
	], inside)
	return streamer
