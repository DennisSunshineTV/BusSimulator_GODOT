class_name WaterLayer
extends TileLayer
## Teiche, Becken und Bäche mit ihren Ufern, Steinen und Durchlässen.


## Oberflächen einer Kachel; Bauwerke werfen Schatten, Wasser und Ufer nicht.
class Built:
	extends RefCounted
	var water: ArrayMesh = ArrayMesh.new()
	var structures: ArrayMesh = ArrayMesh.new()


var _index: WorldIndex
var _materials: WorldMaterials


func _init(index: WorldIndex, materials: WorldMaterials, p_radius: float) -> void:
	_index = index
	_materials = materials
	radius = p_radius


func build(tile: Vector2i) -> Variant:
	var surfaces: WaterSurfaces = _index.water_surfaces(tile)
	var built: Built = Built.new()
	surfaces.water.append_to(built.water, _materials.water)
	surfaces.banks.append_to(built.water, _materials.terrain)
	surfaces.stones.append_to(built.water, _materials.boulder)
	surfaces.walls.append_to(built.structures, _materials.concrete)
	surfaces.fittings.append_to(built.structures, _materials.paint)
	return built if built.water.get_surface_count() > 0 else null


func instantiate(data: Variant) -> Node3D:
	var built: Built = data
	var node: MeshInstance3D = _create(built.water)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if built.structures.get_surface_count() > 0:
		node.add_child(_create(built.structures))
	return node


static func _create(mesh: ArrayMesh) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return node
