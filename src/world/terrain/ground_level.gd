class_name GroundLevel
extends RefCounted
## Sichtbare Bodenhöhe einer Kachel und ihrer Umgebung: Gelände samt Gehwegen und Böschungen der
## Straßen, gemessen an denselben Dreiecken, die gezeichnet werden.

const _CELL: float = 4.0
## So weit über die Kachel hinaus darf gemessen werden.
const REACH: float = 64.0

## Dreiecke in Weltkoordinaten: erst alle Gehwege, ab [member first_bank] Böschungen.
var faces: PackedVector3Array = []
var first_bank: int = 0

var _world: WorldData
var _cells: Dictionary[Vector2i, PackedInt32Array] = {}


## Teuer; [method WorldIndex.ground_level] hebt das Ergebnis auf.
static func create(world: WorldData, index: WorldIndex, tile: Vector2i) -> GroundLevel:
	var level: GroundLevel = GroundLevel.new()
	level._world = world
	var area: Rect2 = WorldStreamer.tile_rect(tile).grow(REACH)
	var roads: RoadLayer = RoadLayer.new(world, index, null, 0.0)
	var builders: Array[RoadLayer.Builder] = []
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			builders.append(roads.build_surfaces(tile + Vector2i(x, y)))
	for builder: RoadLayer.Builder in builders:
		level._add(builder.walks(), builder.origin, area)
	level.first_bank = level.faces.size()
	for builder: RoadLayer.Builder in builders:
		level._add(builder.verge(), builder.origin, area)
	return level


func _add(surface: SurfaceBuilder, origin: Vector3, area: Rect2) -> void:
	for corner: int in range(0, surface.indices.size(), 3):
		var a: Vector3 = surface.vertices[surface.indices[corner]] + origin
		if not area.has_point(Vector2(a.x, a.z)):
			continue
		var b: Vector3 = surface.vertices[surface.indices[corner + 1]] + origin
		var c: Vector3 = surface.vertices[surface.indices[corner + 2]] + origin
		var number: int = faces.size()
		faces.append(a)
		faces.append(b)
		faces.append(c)
		var low: Vector3 = a.min(b).min(c) / _CELL
		var high: Vector3 = a.max(b).max(c) / _CELL
		for x: int in range(floori(low.x), floori(high.x) + 1):
			for y: int in range(floori(low.z), floori(high.z) + 1):
				var cell: Vector2i = Vector2i(x, y)
				if not _cells.has(cell):
					_cells[cell] = PackedInt32Array()
				_cells[cell].append(number)


func height_at(place: Vector2) -> float:
	const MARGIN: float = -0.01
	var height: float = _world.surface_height_at(place)
	var near: PackedInt32Array = _cells.get(Vector2i((place / _CELL).floor()), PackedInt32Array())
	for number: int in near:
		var a: Vector3 = faces[number]
		var b: Vector3 = faces[number + 1] - a
		var c: Vector3 = faces[number + 2] - a
		var area: float = b.x * c.z - c.x * b.z
		if absf(area) < 0.00001:
			continue
		var x: float = place.x - a.x
		var z: float = place.y - a.z
		var u: float = (x * c.z - c.x * z) / area
		var v: float = (b.x * z - x * b.z) / area
		if u >= MARGIN and v >= MARGIN and u + v <= 1.0 - MARGIN:
			height = maxf(height, a.y + u * b.y + v * c.y)
	return height


## Punkt auf dem Boden.
func at(place: Vector2) -> Vector3:
	return Vector3(place.x, height_at(place), place.y)
