class_name CollisionLayer
extends TileLayer
## Unsichtbare Kollisionsformen einer Kachel: Gelände, Fahrbahnen und Hindernisse.
##
## Wird nur im Umkreis des Fahrzeugs geladen und entsteht aus denselben Flächen wie die
## Darstellung, damit Räder genau auf der sichtbaren Straße rollen.


class Piece:
	extends RefCounted
	var layer: int
	var shape: ConcavePolygonShape3D


const GROUND: int = 1
const ROAD: int = 2
const STRUCTURE: int = 4
## Baumstämme zählen nur bis zur Höhe eines Busses.
const _TRUNK_HEIGHT: float = 4.0
## Kantenlänge eines Kollisionsstücks.
const _PIECE_SIZE: float = 64.0

var _index: WorldIndex
var _terrain: TerrainLayer
var _props: PropLayer
var _gardens: PlotLayer
var _yards: YardLayer
var _yard_details: YardDetailLayer
var _fixtures: FixtureLayer
var _trees: TreePlacer
var _cars: CarPlacer


func _init(
	world: WorldData, index: WorldIndex, plots: PlotIndex, materials: WorldMaterials, p_radius: float
) -> void:
	_index = index
	_terrain = TerrainLayer.new(world, null, 1, 0.0)
	_props = PropLayer.new(world, index, materials, 0.0)
	_gardens = PlotLayer.new(world, index, plots, materials, 0.0)
	_yards = YardLayer.new(world, index, materials, 0.0)
	_yard_details = YardDetailLayer.new(world, index, materials, 0.0)
	_fixtures = FixtureLayer.new(world, index, materials, 0.0)
	_trees = TreePlacer.new(world, index, plots)
	_cars = CarPlacer.new(world, index, plots)
	radius = p_radius
	scales_with_quality = false


func build(tile: Vector2i) -> Variant:
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	var origin: Vector3 = Vector3(corner.x, 0.0, corner.y)
	var surfaces: RoadSurfaces = _index.road_surfaces(tile)
	var ground: PackedVector3Array = _terrain.build_surface(tile).faces()
	ground.append_array(surfaces.parts[RoadSurfaces.Part.VERGE].faces())
	ground.append_array(_index.water_surfaces(tile).banks.faces())
	ground.append_array(_gardens.paving_faces(tile))
	var road: PackedVector3Array = []
	for part: SurfaceBuilder in surfaces.paved():
		road.append_array(part.faces())
	var yards: YardMesher = _yards.build_surfaces(tile)
	if yards != null:
		road.append_array(yards.paved_faces())
		ground.append_array(yards.loose_faces())
	var structures: SurfaceBuilder = SurfaceBuilder.new()
	_add_buildings(structures, tile, origin)
	_add_trunks(structures, tile)
	_gardens.add_obstacles(structures, tile)
	_yard_details.add_obstacles(structures, tile)
	_fixtures.add_obstacles(structures, tile)
	CarPlacer.add_obstacles(structures, _cars.place(tile), origin)
	var obstacles: PackedVector3Array = structures.faces()
	obstacles.append_array(surfaces.parts[RoadSurfaces.Part.METAL].faces())
	obstacles.append_array(_props.build_site(tile).obstacle_faces())
	var pieces: Array[Piece] = []
	_split(pieces, GROUND, ground)
	_split(pieces, STRUCTURE, obstacles)
	# Fahrbahnen zuletzt: Sie werden vom Stapelende zuerst eingehängt.
	_split(pieces, ROAD, road)
	return pieces


func instantiate(data: Variant) -> Node3D:
	var tile: CollisionTile = CollisionTile.new()
	tile.pending.assign(data as Array[Piece])
	if Jobs.frame_budget_usec >= Jobs.LOADING_BUDGET_USEC:
		tile.flush()
	return tile


func is_settled(node: Node3D) -> bool:
	return (node as CollisionTile).pending.is_empty()


static func _split(pieces: Array[Piece], layer: int, faces: PackedVector3Array) -> void:
	var cells: Dictionary[Vector2i, PackedVector3Array] = {}
	for at: int in range(0, faces.size(), 3):
		var center: Vector3 = (faces[at] + faces[at + 1] + faces[at + 2]) / 3.0
		var cell: Vector2i = Vector2i(
			floori(center.x / _PIECE_SIZE), floori(center.z / _PIECE_SIZE)
		)
		if not cells.has(cell):
			cells[cell] = PackedVector3Array()
		cells[cell].append(faces[at])
		cells[cell].append(faces[at + 1])
		cells[cell].append(faces[at + 2])
	for cell: Vector2i in cells:
		var piece: Piece = Piece.new()
		piece.layer = layer
		piece.shape = ConcavePolygonShape3D.new()
		piece.shape.backface_collision = layer == STRUCTURE
		piece.shape.set_faces(cells[cell])
		pieces.append(piece)


func _add_buildings(target: SurfaceBuilder, tile: Vector2i, origin: Vector3) -> void:
	for building: BuildingData in WorldIndex.items(_index.buildings, tile):
		if building.kind == WorldTypes.BuildingKind.CANOPY:
			continue
		var low: float = building.ground_height - 1.0
		var high: float = building.floor_height + building.levels * 2.7
		for index: int in building.footprint.size():
			var a: Vector2 = building.footprint[index - 1]
			var b: Vector2 = building.footprint[index]
			target.add_quad(
				Vector3(a.x, high, a.y) - origin, Vector3(b.x, high, b.y) - origin,
				Vector3(b.x, low, b.y) - origin, Vector3(a.x, low, a.y) - origin, Rect2()
			)


func _add_trunks(target: SurfaceBuilder, tile: Vector2i) -> void:
	var batches: Dictionary[Vector3i, TreePlacer.Batch] = _trees.place(tile, 1)
	for key: Vector3i in batches:
		var species: TreeSpecies = TreeSpecies.of(TreeSpecies.species_of(key.z))
		if species.habit in [TreeSpecies.Habit.SHRUB, TreeSpecies.Habit.COLUMN]:
			continue
		var trunk: float = species.trunk_radius
		var buffer: PackedFloat32Array = batches[key].buffer
		for at: int in range(0, buffer.size(), TreePlacer.Batch.STRIDE):
			var foot: Vector3 = Vector3(buffer[at + 3], buffer[at + 7], buffer[at + 11])
			var thickness: float = trunk * buffer[at + 5]
			target.add_tube(
				foot, foot + Vector3.UP * _TRUNK_HEIGHT * minf(buffer[at + 5], 1.0),
				thickness, thickness, 4
			)
