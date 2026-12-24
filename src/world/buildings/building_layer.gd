class_name BuildingLayer
extends TileLayer
## Gebäude einer Kachel; wahlweise die Grundkörper oder die Details für die Nähe.

var _world: WorldData
var _index: WorldIndex
var _materials: WorldMaterials
var _details: bool


func _init(
	world: WorldData, index: WorldIndex, materials: WorldMaterials, details: bool, p_radius: float
) -> void:
	_world = world
	_index = index
	_materials = materials
	_details = details
	radius = p_radius


func build(tile: Vector2i) -> Variant:
	var buildings: Array = WorldIndex.items(_index.buildings, tile)
	if buildings.is_empty():
		return null
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	var origin: Vector3 = Vector3(corner.x, 0.0, corner.y)
	var mesh: ArrayMesh = ArrayMesh.new()
	if _details:
		var fine: BuildingDetailMesher = BuildingDetailMesher.new(origin, _index)
		for building: BuildingData in buildings:
			fine.add(BuildingModel.create(building, _world, _index))
		fine.stone.append_to(mesh, _materials.concrete, true)
		fine.metal.append_to(mesh, _materials.zinc)
	else:
		var coarse: BuildingMesher = BuildingMesher.new(origin)
		for building: BuildingData in buildings:
			coarse.add(BuildingModel.create(building, _world, _index))
		coarse.solids.append_to(mesh, _materials.facade)
		coarse.openings.append_to(mesh, _materials.opening)
	return mesh if mesh.get_surface_count() > 0 else null


func instantiate(data: Variant) -> Node3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = data
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED if _details else GeometryInstance3D.GI_MODE_STATIC
	return node
