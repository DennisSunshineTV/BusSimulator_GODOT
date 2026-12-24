class_name TreeLayer
extends TileLayer
## Bäume und Sträucher als Instanzen. In der Nähe je Teilstück mit drei
## Detailstufen, in der Ferne nur als vereinfachte Kronen.

const _PARTS: int = 4
const _FULL_DISTANCE: float = 95.0
const _REDUCED_DISTANCE: float = 260.0
const _HYSTERESIS: float = 6.0

var _placer: TreePlacer
var _library: VegetationLibrary
var _is_near: bool


func _init(
	world: WorldData, index: WorldIndex, library: VegetationLibrary, near: bool, p_radius: float
) -> void:
	_placer = TreePlacer.new(world, index)
	_library = library
	_is_near = near
	radius = p_radius
	scales_with_quality = not near
	priority_factor = 1.2


func build(tile: Vector2i) -> Variant:
	var batches: Dictionary[Vector3i, TreePlacer.Batch] = _placer.place(tile, _PARTS if _is_near else 1)
	if batches.is_empty():
		return null
	var result: Array[MultiMesh] = []
	for key: Vector3i in batches:
		var stages: Array[TreeMeshBuilder.Detail] = [TreeMeshBuilder.Detail.FAR]
		if _is_near:
			stages = [
				TreeMeshBuilder.Detail.FULL, TreeMeshBuilder.Detail.REDUCED,
				TreeMeshBuilder.Detail.FAR
			]
		for detail: TreeMeshBuilder.Detail in stages:
			var instances: MultiMesh = MultiMesh.new()
			instances.transform_format = MultiMesh.TRANSFORM_3D
			instances.use_custom_data = true
			instances.mesh = _library.mesh(key.z as TreeSpecies.Id, detail)
			instances.instance_count = batches[key].count()
			instances.buffer = batches[key].buffer
			result.append(instances)
	return result


func instantiate(data: Variant) -> Node3D:
	var root: Node3D = Node3D.new()
	var instances: Array[MultiMesh] = data
	for index: int in instances.size():
		var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
		node.multimesh = instances[index]
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if _is_near:
			_set_range(node, index % 3 as TreeMeshBuilder.Detail)
		else:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)
	return root


static func _set_range(node: GeometryInstance3D, detail: TreeMeshBuilder.Detail) -> void:
	node.visibility_range_begin_margin = _HYSTERESIS
	node.visibility_range_end_margin = _HYSTERESIS
	match detail:
		TreeMeshBuilder.Detail.FULL:
			node.visibility_range_end = _FULL_DISTANCE
		TreeMeshBuilder.Detail.REDUCED:
			node.visibility_range_begin = _FULL_DISTANCE
			node.visibility_range_end = _REDUCED_DISTANCE
		TreeMeshBuilder.Detail.FAR:
			node.visibility_range_begin = _REDUCED_DISTANCE
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
