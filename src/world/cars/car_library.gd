class_name CarLibrary
extends RefCounted
## Meshes aller Automodelle mit Detailstufen und die gemeinsame Verteilung von Modell und Farbe.

## Zugelassene Wagen in Deutschland sind meist grau, schwarz oder weiß.
const _PAINTS: Array[Color] = [
	Color(0.56, 0.58, 0.6), Color(0.4, 0.42, 0.44), Color(0.24, 0.25, 0.27), Color(0.07, 0.07, 0.08),
	Color(0.05, 0.05, 0.06), Color(0.86, 0.87, 0.87), Color(0.88, 0.88, 0.86), Color(0.12, 0.2, 0.34),
	Color(0.16, 0.27, 0.42), Color(0.38, 0.05, 0.06), Color(0.3, 0.27, 0.23), Color(0.17, 0.25, 0.21),
	Color(0.34, 0.35, 0.37), Color(0.62, 0.64, 0.65), Color(0.1, 0.1, 0.11),
]
## Obere Grenzen der Zufallswerte je Modell.
const _SHARES: Array[float] = [0.42, 0.7, 0.92, 1.0]

static var _shared: CarLibrary

var meshes: Array[ArrayMesh] = []


static func shared() -> CarLibrary:
	if _shared == null:
		_shared = CarLibrary.new()
	return _shared


func _init() -> void:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = preload("res://src/world/cars/car.gdshader")
	for id: int in CarShape.Id.size():
		var mesh: ArrayMesh = ArrayMesh.new()
		CarMesher.build(id as CarShape.Id).append_to(mesh, material)
		meshes.append(MeshLodBuilder.with_lods(mesh))


static func model_of(look: int) -> CarShape.Id:
	var share: float = (look % 997) / 997.0
	for id: int in _SHARES.size():
		if share < _SHARES[id]:
			return id as CarShape.Id
	return CarShape.Id.COMPACT


static func paint_of(look: int) -> Color:
	# Handwerkerwagen sind fast immer weiß.
	if model_of(look) == CarShape.Id.VAN and (look >> 12) % 4 != 0:
		return _PAINTS[5]
	return _PAINTS[(look >> 10) % _PAINTS.size()]
