class_name TreeLayer
extends TileLayer
## Pflanzen einer Kachel in einer der drei Detailstufen aus [VegetationLibrary]. Alle Stufen
## stehen gleichzeitig bereit, die Shader zeigen je Baum die passende.

enum Stage { FULL, REDUCED, IMAGE }

const _PARTS: PackedInt32Array = [8, 4, 1]
const _IMAGE_RADIUS: float = 1500.0

var _placer: TreePlacer
var _library: VegetationLibrary
var _stage: Stage


func _init(
	placer: TreePlacer, library: VegetationLibrary, stage: Stage
) -> void:
	_placer = placer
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
	var batches: Dictionary[Vector3i, TreePlacer.Batch] = _placer.place(
		tile, _PARTS[_stage], _stage != Stage.IMAGE
	)
	if batches.is_empty():
		return null
	match _stage:
		Stage.FULL:
			var buffers: Dictionary[Vector3i, PackedFloat32Array] = {}
			for key: Vector3i in batches:
				buffers[key] = batches[key].buffer
			return buffers
		Stage.REDUCED:
			var pieces: Dictionary[Vector2i, Dictionary] = {}
			for key: Vector3i in batches:
				var piece: Vector2i = Vector2i(key.x, key.y)
				if not pieces.has(piece):
					pieces[piece] = {} as Dictionary[int, PackedFloat32Array]
				pieces[piece][key.z] = batches[key].buffer
			var trees: Array[PartAtlas.Batch] = []
			for piece: Dictionary[int, PackedFloat32Array] in pieces.values():
				trees.append_array(_library.reduced.collect(piece, false))
			return trees
	# Fernbilder aller Arten teilen sich ein Mesh und damit einen Zeichenaufruf.
	var images: MultiMesh = NearInstances.create_multimesh(_library.image_mesh)
	var buffer: PackedFloat32Array = []
	for batch: TreePlacer.Batch in batches.values():
		buffer.append_array(batch.buffer)
	images.instance_count = floori(buffer.size() / float(TreePlacer.Batch.STRIDE))
	images.buffer = buffer
	return images


func instantiate(data: Variant) -> Node3D:
	if _stage == Stage.FULL:
		return NearInstances.new(
			data as Dictionary[Vector3i, PackedFloat32Array], _PARTS[_stage], false, _library.full_mesh,
			func() -> float: return _library.full_range() + VegetationLibrary.FADE
		)
	if _stage == Stage.IMAGE:
		var images: MultiMeshInstance3D = MultiMeshInstance3D.new()
		images.multimesh = data
		images.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		return images
	var root: Node3D = Node3D.new()
	PartAtlas.add_nodes(root, data as Array[PartAtlas.Batch])
	for node: MultiMeshInstance3D in root.get_children():
		# Gemessen wird bis zur Mitte des Teilstücks.
		var half: float = node.multimesh.custom_aabb.size.length() * 0.5
		node.visibility_range_end = VegetationLibrary.widest_range(false) + half
	return root
