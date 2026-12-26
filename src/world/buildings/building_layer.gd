class_name BuildingLayer
extends TileLayer
## Gebäude; wahlweise die Grundkörper, je vier Kacheln in einem Stück, oder die Details für die Nähe.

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
	span = 1 if details else 2


func build(piece: Vector2i) -> Variant:
	var buildings: Array = []
	for tile: Vector2i in tiles_of(piece):
		buildings.append_array(WorldIndex.items(_index.buildings, tile))
	if buildings.is_empty():
		return null
	var corner: Vector2 = rect_of(piece).position
	var origin: Vector3 = Vector3(corner.x, 0.0, corner.y)
	var world: WorldData = _world.local()
	if _details:
		var fine: BuildingDetailMesher = BuildingDetailMesher.new(origin, _index)
		for building: BuildingData in buildings:
			fine.add(BuildingModel.create(building, world, _index))
		return [
			fine.canvas.to_mesh(_materials),
			PartSorter.collect(_materials.building_kit().atlas, fine.canvas.parts.buffers),
			fine.labels
		]
	var coarse: BuildingMesher = BuildingMesher.new(origin)
	for building: BuildingData in buildings:
		coarse.add(BuildingModel.create(building, world, _index))
	var mesh: TileMesh = TileMesh.new()
	mesh.add_raised(coarse.solids, _materials.facade)
	mesh.add_flat(coarse.openings, _materials.opening)
	return mesh if not mesh.is_empty() else null


func instantiate(data: Variant) -> Node3D:
	if not _details:
		var shells: Node3D = (data as TileMesh).instantiate(GeometryInstance3D.GI_MODE_STATIC)
		shells.add_to_group(InteriorCuts.GROUP)
		return shells
	var content: Array = data
	var node: Node3D = (content[0] as TileMesh).instantiate()
	PartSorter.add_nodes(node, content[1] as Array[PartSorter.Batch])
	for spec: LabelSpec in content[2] as Array[LabelSpec]:
		node.add_child(spec.instantiate())
	return node
