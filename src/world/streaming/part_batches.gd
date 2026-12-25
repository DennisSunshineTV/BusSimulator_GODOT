class_name PartBatches
extends RefCounted
## Sammelt, wo vorgefertigte Bauteile aus einem [PartAtlas] stehen.

## Werte je Exemplar im Speicherformat von [member MultiMesh.buffer]: Lage, Farbe und die Nummer
## des Splitters, die [method PartSorter.collect] einträgt.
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
		basis.x.z, basis.y.z, basis.z.z, foot.z, color.r, color.g, color.b, 0.0,
	])
