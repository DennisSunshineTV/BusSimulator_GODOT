class_name PartBatches
extends RefCounted
## Sammelt, wo vorgefertigte Bauteile stehen. Je Teil entsteht ein [MultiMesh].

## Werte je Exemplar im Speicherformat von [member MultiMesh.buffer]: Lage und Farbe.
const STRIDE: int = 16

var buffers: Dictionary[int, PackedFloat32Array] = {}


## [param at] ist relativ zur Kachelecke und darf dehnen und scheren.
func place(part: int, at: Transform3D, color: Color) -> void:
	if not buffers.has(part):
		buffers[part] = PackedFloat32Array()
	var basis: Basis = at.basis
	var foot: Vector3 = at.origin
	buffers[part].append_array([
		basis.x.x, basis.y.x, basis.z.x, foot.x, basis.x.y, basis.y.y, basis.z.y, foot.y,
		basis.x.z, basis.y.z, basis.z.z, foot.z, color.r, color.g, color.b, 1.0,
	])


## Alle Teile, die [param is_wanted] nicht aussortiert, mit ihren Meshes aus [param meshes].
func to_multimeshes(meshes: Array[ArrayMesh], is_wanted: Callable = Callable()) -> Array[MultiMesh]:
	var result: Array[MultiMesh] = []
	for part: int in buffers:
		if is_wanted.is_valid() and not is_wanted.call(part):
			continue
		var batch: MultiMesh = NearInstances.create_multimesh(meshes[part], true)
		batch.instance_count = floori(buffers[part].size() / float(STRIDE))
		batch.buffer = buffers[part]
		result.append(batch)
	return result


## Hängt die Exemplare als Knoten an die Kachel.
static func add_nodes(parent: Node3D, batches: Array[MultiMesh]) -> void:
	for batch: MultiMesh in batches:
		var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
		node.multimesh = batch
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		parent.add_child(node)
