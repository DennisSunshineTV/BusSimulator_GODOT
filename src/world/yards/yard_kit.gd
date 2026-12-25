class_name YardKit
extends RefCounted
## Vorgefertigtes Lagergut. Kacheln speichern nur, wo welches Teil steht.

## Ausführungen je [enum YardData.Goods].
const LOOKS: int = 4

var atlas: PartAtlas = PartAtlas.new()


func _init(materials: WorldMaterials) -> void:
	for goods: int in YardData.Goods.size():
		for look: int in LOOKS:
			atlas.add(
				GoodsMesher.build(goods as YardData.Goods, look).surfaces(materials), PartAtlas.Role.SOLID,
				GoodsMesher.build(goods as YardData.Goods, look, true).surfaces(materials)
			)
	atlas.finish()


## Nummer des Bauteils; [param look] ist eine beliebige Zufallszahl.
static func part(goods: YardData.Goods, look: int) -> int:
	return goods * LOOKS + absi(look) % LOOKS
