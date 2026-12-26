class_name PersonModel
extends RefCounted
## Fertiger Mensch mit Mesh, Skelett und Bewegungen. Mehrere [Person]en können ihn teilen.

var shape: PersonShape
var rig: PersonRig
var clips: PersonClips
var mesh: ArrayMesh
## Rucksack auf dem Rücken und auf dem Schoß, sonst [code]null[/code].
var pack: ArrayMesh
var lap: ArrayMesh
var skin: Skin


## Rechnet alles außer den Materialien; für Hintergrundthreads geeignet.
static func build(number: int, temperature: float) -> PersonModel:
	return of(PersonShape.create(number, temperature))


## Mensch mit vorgegebener Erscheinung.
static func of(p_shape: PersonShape) -> PersonModel:
	var model: PersonModel = PersonModel.new()
	var draft: PersonMesher.Draft = PersonMesher.build(p_shape)
	model.shape = draft.shape
	model.rig = draft.rig
	model.clips = PersonClips.build(draft.rig)
	model.mesh = draft.to_mesh(null, null)
	if draft.has_pack():
		model.pack = PersonMesher.Draft.to_pack_mesh(draft.pack, null)
		model.lap = PersonMesher.Draft.to_pack_mesh(draft.lap, null)
	model.skin = draft.rig.create_skin()
	return model


## Setzt die Materialien; gehört in den Hauptthread.
func paint() -> void:
	var body: ShaderMaterial = PersonMaterials.create_body(shape)
	mesh.surface_set_material(0, body)
	if mesh.get_surface_count() > 1:
		mesh.surface_set_material(1, PersonMaterials.create_hair(shape))
	if pack != null:
		pack.surface_set_material(0, body)
		lap.surface_set_material(0, body)
