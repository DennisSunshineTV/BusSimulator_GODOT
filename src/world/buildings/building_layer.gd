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
	var world: WorldData = _world.local()
	if _details:
		var fine: BuildingDetailMesher = BuildingDetailMesher.new(origin, _index)
		for building: BuildingData in buildings:
			fine.add(BuildingModel.create(building, world, _index))
		return [
			fine.canvas.to_mesh(_materials), _materials.building_kit().atlas.collect(fine.canvas.parts.buffers),
			fine.labels
		]
	else:
		var coarse: BuildingMesher = BuildingMesher.new(origin)
		for building: BuildingData in buildings:
			coarse.add(BuildingModel.create(building, world, _index))
		coarse.solids.append_to(mesh, _materials.facade)
		coarse.openings.append_to(mesh, _materials.opening)
	return mesh if mesh.get_surface_count() > 0 else null


func instantiate(data: Variant) -> Node3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	if not _details:
		node.mesh = data
		node.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		return node
	var content: Array = data
	node.mesh = content[0]
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	PartAtlas.add_nodes(node, content[1] as Array[PartAtlas.Batch])
	for spec: LabelSpec in content[2] as Array[LabelSpec]:
		node.add_child(spec.instantiate())
	return node
