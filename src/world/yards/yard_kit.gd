class_name YardKit
extends RefCounted
## Vorgefertigtes Lagergut. Kacheln speichern nur, wo welches Teil steht.

## Ausführungen je [enum YardData.Goods].
const LOOKS: int = 4

var meshes: Array[ArrayMesh] = []


func _init(materials: WorldMaterials) -> void:
	for goods: int in YardData.Goods.size():
		for look: int in LOOKS:
			meshes.append(MeshLodBuilder.with_lods(
				GoodsMesher.build(goods as YardData.Goods, look).to_mesh(materials)
			))


## Nummer des Bauteils; [param look] ist eine beliebige Zufallszahl.
static func part(goods: YardData.Goods, look: int) -> int:
	return goods * LOOKS + absi(look) % LOOKS
