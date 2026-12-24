class_name StreamSurfaces
extends RefCounted
## Bäche einer Kachel, gemeinsam benutzt von Bild, Bodenhöhe, Bewuchs und Kollision.

## Alle Flächen zählen ab hier.
var origin: Vector3
var water: SurfaceBuilder = SurfaceBuilder.new()
## Ufer, bedeckt das grobe Gelände.
var banks: SurfaceBuilder = SurfaceBuilder.new()
var stones: SurfaceBuilder = SurfaceBuilder.new()
## Stirnwände der Durchlässe und ihre dunklen Rohre.
var walls: SurfaceBuilder = SurfaceBuilder.new()
var pipes: SurfaceBuilder = SurfaceBuilder.new()
## Umrisse in Weltkoordinaten: üppig bewachsen und frei von Bewuchs.
var shores: Array[PackedVector2Array] = []
var beds: Array[PackedVector2Array] = []


static func create(world: WorldData, index: WorldIndex, tile: Vector2i) -> StreamSurfaces:
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	var result: StreamSurfaces = StreamSurfaces.new()
	result.origin = Vector3(corner.x, 0.0, corner.y)
	var steps: Array[Array] = []
	for entry: Array in WorldIndex.items(index.lines, tile):
		var line: LinearFeature = entry[0]
		if line.kind == WorldTypes.LineKind.STREAM:
			steps.append(entry)
	if steps.is_empty():
		return result
	var mesher: StreamMesher = StreamMesher.new(world, index, tile, result)
	for entry: Array in steps:
		mesher.add(entry[0] as LinearFeature, entry[1] as int)
	return result
