class_name PersonMesher
extends RefCounted
## Baut aus der Beschreibung eines Menschen sein Mesh. Für Hintergrundthreads geeignet.


## Fertige Oberfläche mit Skelettdaten, noch ohne Knoten.
class Draft:
	extends RefCounted
	var shape: PersonShape
	var rig: PersonRig
	var body: SkinBuilder = SkinBuilder.new()
	var hair: SkinBuilder = SkinBuilder.new()
	## Rucksack auf dem Rücken und auf dem Schoß; leer, wenn der Mensch keinen trägt.
	var pack: SkinBuilder = SkinBuilder.new()
	var lap: SkinBuilder = SkinBuilder.new()

	func to_mesh(body_material: Material, hair_material: Material) -> ArrayMesh:
		var mesh: ArrayMesh = ArrayMesh.new()
		body.append_to(mesh, body_material)
		hair.append_to(mesh, hair_material)
		return MeshLodBuilder.with_lods(mesh)

	func has_pack() -> bool:
		return not pack.indices.is_empty()

	static func to_pack_mesh(source: SkinBuilder, material: Material) -> ArrayMesh:
		var mesh: ArrayMesh = ArrayMesh.new()
		source.append_to(mesh, material)
		return MeshLodBuilder.with_lods(mesh)


static func build(shape: PersonShape) -> Draft:
	var draft: Draft = Draft.new()
	draft.shape = shape
	draft.rig = PersonRig.create(shape)
	var profile: BodyProfile = BodyProfile.create(draft.rig)
	TopMesher.build(draft.body, profile)
	LegMesher.build(draft.body, profile)
	for side: int in 2:
		HandMesher.build(draft.body, profile, side)
	CarryMesher.build(draft.body, draft.pack, draft.lap, profile)
	var head: HeadMesher = HeadMesher.build(draft.body, profile)
	HeadwearMesher.build(draft.body, head, shape)
	HairMesher.build(draft.hair, head, profile)
	return draft
