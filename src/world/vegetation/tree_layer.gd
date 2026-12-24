class_name TreeLayer
extends TileLayer
## Pflanzen einer Kachel in einer der drei Detailstufen aus [VegetationLibrary]. Alle Stufen
## stehen gleichzeitig bereit, die Shader zeigen je Baum die passende.

enum Stage { FULL, REDUCED, IMAGE }

const _PARTS: PackedInt32Array = [8, 4, 2]
const _IMAGE_RADIUS: float = 1500.0

var _placer: TreePlacer
var _library: VegetationLibrary
var _stage: Stage


func _init(
	world: WorldData, index: WorldIndex, library: VegetationLibrary, stage: Stage
) -> void:
	_placer = TreePlacer.new(world, index)
	_library = library
	_stage = stage
	# Reichweite der Stufe und etwas Vorlauf zum Laden.
	const AHEAD: float = 30.0
	radius = _IMAGE_RADIUS
	if stage != Stage.IMAGE:
		radius = VegetationLibrary.widest_range(stage == Stage.FULL) + AHEAD
	scales_with_quality = stage == Stage.IMAGE
	priority_factor = 1.2


func build(tile: Vector2i) -> Variant:
	var batches: Dictionary[Vector3i, TreePlacer.Batch] = _placer.place(tile, _PARTS[_stage])
	if batches.is_empty():
		return null
	match _stage:
		Stage.FULL:
			return batches
		Stage.REDUCED:
			var trees: Array[MultiMesh] = []
			for key: Vector3i in batches:
				trees.append(_fill(create_multimesh(_library.reduced_mesh(key.z)), batches[key].buffer))
			return trees
	# Fernbilder aller Arten teilen sich ein Mesh, je Viertel der Kachel ein Zeichenaufruf.
	var merged: Dictionary[Vector2i, PackedFloat32Array] = {}
	for key: Vector3i in batches:
		var part: Vector2i = Vector2i(key.x, key.y)
		var collected: PackedFloat32Array = merged.get(part, PackedFloat32Array())
		collected.append_array(batches[key].buffer)
		merged[part] = collected
	var images: Array[MultiMesh] = []
	for part: Vector2i in merged:
		images.append(_fill(create_multimesh(_library.image_mesh), merged[part]))
	return images


func instantiate(data: Variant) -> Node3D:
	if _stage == Stage.FULL:
		return NearTrees.new(data as Dictionary[Vector3i, TreePlacer.Batch], _PARTS[_stage], _library)
	var root: Node3D = Node3D.new()
	for instances: MultiMesh in data as Array[MultiMesh]:
		var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
		node.multimesh = instances
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if _stage == Stage.REDUCED:
			# Gemessen wird bis zur Mitte des Teilstücks.
			var half: float = WorldStreamer.TILE_SIZE / _PARTS[_stage] * sqrt(0.5)
			node.visibility_range_end = VegetationLibrary.widest_range(false) + half
		root.add_child(node)
	return root


static func create_multimesh(mesh: Mesh) -> MultiMesh:
	var instances: MultiMesh = MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.mesh = mesh
	return instances


static func _fill(instances: MultiMesh, buffer: PackedFloat32Array) -> MultiMesh:
	instances.instance_count = floori(buffer.size() / float(TreePlacer.Batch.STRIDE))
	instances.buffer = buffer
	return instances
