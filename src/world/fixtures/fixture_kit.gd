class_name FixtureKit
extends RefCounted
## Vorgefertigte Gegenstände für [FixtureLayer]. Kacheln speichern nur, wo welcher steht.

## Ausführungen je [enum Fixture.Kind].
const LOOKS: int = 4

var meshes: Array[ArrayMesh] = []


func _init(materials: WorldMaterials) -> void:
	for kind: int in Fixture.Kind.size():
		for look: int in LOOKS:
			meshes.append(MeshLodBuilder.with_lods(build(kind as Fixture.Kind, look).to_mesh(materials)))


static func build(kind: Fixture.Kind, look: int) -> PlotCanvas:
	if kind >= Fixture.Kind.GRAVE:
		var graves: GraveMesher = GraveMesher.new()
		graves.random.seed = hash(kind * 61 + look)
		graves.add(kind, look)
		return graves.canvas
	if kind >= Fixture.Kind.SLIDE:
		var toys: PlayThings = PlayThings.new()
		toys.random.seed = hash(kind * 61 + look)
		toys.add(kind, look)
		return toys.canvas
	var things: StreetThings = StreetThings.new()
	things.random.seed = hash(kind * 61 + look)
	things.add(kind, look)
	return things.canvas


## Nummer des Bauteils; [param look] ist eine beliebige Zufallszahl.
static func part(kind: Fixture.Kind, look: int) -> int:
	return kind * LOOKS + absi(look) % LOOKS
