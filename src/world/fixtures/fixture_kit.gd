class_name FixtureKit
extends RefCounted
## Vorgefertigte Gegenstände für [FixtureLayer]. Kacheln speichern nur, wo welcher steht.

## Ausführungen je [enum Fixture.Kind].
const LOOKS: int = 4

var atlas: PartAtlas = PartAtlas.new()


func _init(materials: WorldMaterials) -> void:
	for kind: int in Fixture.Kind.size():
		for look: int in LOOKS:
			atlas.add(
				build(kind as Fixture.Kind, look).surfaces(materials), PartAtlas.Role.SOLID,
				build(kind as Fixture.Kind, look, true).surfaces(materials)
			)
	atlas.finish()


## [param is_coarse]: schlichte Fassung für die Ferne.
static func build(kind: Fixture.Kind, look: int, is_coarse: bool = false) -> PlotCanvas:
	if kind >= Fixture.Kind.GRAVE:
		var graves: GraveMesher = GraveMesher.new(is_coarse)
		graves.random.seed = hash(kind * 61 + look)
		graves.add(kind, look)
		return graves.canvas
	if kind >= Fixture.Kind.SLIDE:
		var toys: PlayThings = PlayThings.new(is_coarse)
		toys.random.seed = hash(kind * 61 + look)
		toys.add(kind, look)
		return toys.canvas
	var things: StreetThings = StreetThings.new(is_coarse)
	things.random.seed = hash(kind * 61 + look)
	things.add(kind, look)
	return things.canvas


## Nummer des Bauteils; [param look] ist eine beliebige Zufallszahl.
static func part(kind: Fixture.Kind, look: int) -> int:
	return kind * LOOKS + absi(look) % LOOKS
