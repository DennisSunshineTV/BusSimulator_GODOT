class_name WaterSurfaces
extends RefCounted
## Gewässer einer Kachel, gemeinsam benutzt von Bild, Bodenhöhe, Bewuchs und Kollision.

## Alle Flächen zählen ab hier.
var origin: Vector3
var water: SurfaceBuilder = SurfaceBuilder.new()
## Ufer, bedeckt das grobe Gelände.
var banks: SurfaceBuilder = SurfaceBuilder.new()
var stones: SurfaceBuilder = SurfaceBuilder.new()
## Beton: Stirnwände der Durchlässe und Klärbecken.
var walls: SurfaceBuilder = SurfaceBuilder.new()
## Lackierte Teile: dunkle Rohre und Stege.
var fittings: SurfaceBuilder = SurfaceBuilder.new()
## Umrisse in Weltkoordinaten: üppig bewachsen und frei von Bewuchs.
var shores: Array[PackedVector2Array] = []
var beds: Array[PackedVector2Array] = []


static func create(world: WorldData, index: WorldIndex, tile: Vector2i) -> WaterSurfaces:
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	var result: WaterSurfaces = WaterSurfaces.new()
	result.origin = Vector3(corner.x, 0.0, corner.y)
	var steps: Array[Array] = []
	for entry: Array in WorldIndex.items(index.lines, tile):
		var line: LinearFeature = entry[0]
		if line.kind == WorldTypes.LineKind.STREAM:
			steps.append(entry)
	var basins: Array = WorldIndex.items(index.basins, tile)
	if steps.is_empty() and basins.is_empty():
		return result
	var channels: WaterChannels = WaterChannels.new(index, tile)
	var streams: StreamMesher = StreamMesher.new(world, channels, result)
	for entry: Array in steps:
		streams.add(entry[0] as LinearFeature, entry[1] as int)
	var ponds: PondMesher = PondMesher.new(world, channels, result, tile)
	for basin: BasinData in basins:
		match basin.kind:
			BasinData.Kind.POND:
				ponds.add(basin)
			BasinData.Kind.TANK:
				if WorldStreamer.tile_of(basin.outline[0]) == tile:
					TankMesher.add(result, basin)
	return result
