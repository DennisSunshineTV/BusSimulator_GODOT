class_name GroundLevel
extends RefCounted
## Sichtbare Bodenhöhe einer Kachel und ihrer Umgebung: Gelände samt Gehwegen und Böschungen der
## Straßen, gemessen an denselben Dreiecken, die gezeichnet werden. Dazu die Decke der Höfe.

const _CELL: float = 4.0
## So weit über die Kachel hinaus darf gemessen werden.
const REACH: float = 64.0

## Dreiecke in Weltkoordinaten: erst alle Gehwege, ab [member first_bank] Böschungen und Bachufer.
var faces: PackedVector3Array = []
var first_bank: int = 0

var _world: WorldData
var _cells: Dictionary[Vector2i, PackedInt32Array] = {}
## Fahrbahnen und Kreuzungen, getrennt vom Boden daneben.
var _road_faces: PackedVector3Array = []
var _road_cells: Dictionary[Vector2i, PackedInt32Array] = {}
var _deck: YardDeck


## Teuer; [method WorldIndex.ground_level] hebt das Ergebnis auf.
static func create(world: WorldData, index: WorldIndex, tile: Vector2i) -> GroundLevel:
	var level: GroundLevel = GroundLevel.new()
	level._world = world
	var area: Rect2 = WorldStreamer.tile_rect(tile).grow(REACH)
	var tiles: Array[RoadSurfaces] = []
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			tiles.append(index.road_surfaces(tile + Vector2i(x, y)))
	for surfaces: RoadSurfaces in tiles:
		for surface: SurfaceBuilder in surfaces.walks():
			_add(level.faces, level._cells, surface, surfaces.origin, area)
		for surface: SurfaceBuilder in surfaces.roads.values():
			_add(level._road_faces, level._road_cells, surface, surfaces.origin, area)
	level.first_bank = level.faces.size()
	for surfaces: RoadSurfaces in tiles:
		_add(level.faces, level._cells, surfaces.parts[RoadSurfaces.Part.VERGE], surfaces.origin, area)
		_add(level.faces, level._cells, surfaces.covered, surfaces.origin, area)
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			var streams: StreamSurfaces = index.stream_surfaces(tile + Vector2i(x, y))
			_add(level.faces, level._cells, streams.banks, streams.origin, area)
	level._deck = YardDeck.new(world)
	var yards: Dictionary[YardData, bool] = {}
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			for yard: YardData in WorldIndex.items(index.yards, tile + Vector2i(x, y)):
				yards[yard] = true
	for yard: YardData in yards:
		level._deck.add(yard, area)
	return level


static func _add(
	target: PackedVector3Array, cells: Dictionary[Vector2i, PackedInt32Array],
	surface: SurfaceBuilder, origin: Vector3, area: Rect2
) -> void:
	# Lokale Felder: Zugriffe über das geteilte Objekt hielten andere Threads auf.
	var vertices: PackedVector3Array = surface.vertices
	var indices: PackedInt32Array = surface.indices
	for corner: int in range(0, indices.size(), 3):
		var a: Vector3 = vertices[indices[corner]] + origin
		if not area.has_point(Vector2(a.x, a.z)):
			continue
		var b: Vector3 = vertices[indices[corner + 1]] + origin
		var c: Vector3 = vertices[indices[corner + 2]] + origin
		var number: int = target.size()
		target.append(a)
		target.append(b)
		target.append(c)
		var low: Vector3 = a.min(b).min(c) / _CELL
		var high: Vector3 = a.max(b).max(c) / _CELL
		for x: int in range(floori(low.x), floori(high.x) + 1):
			for y: int in range(floori(low.z), floori(high.z) + 1):
				var cell: Vector2i = Vector2i(x, y)
				if not cells.has(cell):
					cells[cell] = PackedInt32Array()
				cells[cell].append(number)


func height_at(place: Vector2) -> float:
	return maxf(_world.surface_height_at(place), _top_at(faces, _cells, place))


## Höhe der Fahrbahn an einer Stelle; [code]-INF[/code], wo keine ist.
func road_height_at(place: Vector2) -> float:
	return _top_at(_road_faces, _road_cells, place)


static func _top_at(
	source: PackedVector3Array, cells: Dictionary[Vector2i, PackedInt32Array], place: Vector2
) -> float:
	const MARGIN: float = -0.01
	var height: float = -INF
	var near: PackedInt32Array = cells.get(Vector2i((place / _CELL).floor()), PackedInt32Array())
	for number: int in near:
		var a: Vector3 = source[number]
		var b: Vector3 = source[number + 1] - a
		var c: Vector3 = source[number + 2] - a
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


## Höhe der befestigten Decke; nur auf Höfen gültig.
func deck_height_at(place: Vector2) -> float:
	return _deck.height_at(place, self)


func deck_at(place: Vector2) -> Vector3:
	return Vector3(place.x, _deck.height_at(place, self), place.y)


## Ob die Stelle auf der Kante zwischen einem Hof und einer Straße liegt.
func is_yard_joint(place: Vector2) -> bool:
	return _deck.is_joint(place)


## Punkt auf dem Boden.
func at(place: Vector2) -> Vector3:
	return Vector3(place.x, height_at(place), place.y)
