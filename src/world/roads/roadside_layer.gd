class_name RoadsideLayer
extends TileLayer
## Rinnen, Bordsteine, Gehwege und Bankette, dazu die Deckel in Fahrbahn und Gehweg.

var _index: WorldIndex
var _materials: WorldMaterials


func _init(index: WorldIndex, materials: WorldMaterials, p_radius: float) -> void:
	_index = index
	_materials = materials
	radius = p_radius
	priority_factor = 0.8


func build(tile: Vector2i) -> Variant:
	var surfaces: RoadSurfaces = _index.road_surfaces(tile)
	var mesh: TileMesh = TileMesh.new()
	for walk: int in RoadSurfaces.WALKS.size():
		mesh.add_flat(surfaces.parts[RoadSurfaces.WALKS[walk]], _materials.walks[walk], true)
	mesh.add_raised(surfaces.parts[RoadSurfaces.Part.STONE], _materials.stonework)
	mesh.add_flat(surfaces.parts[RoadSurfaces.Part.VERGE], _materials.terrain)
	mesh.add_flat(Ironwork.plan(_index, tile).to_mesh(surfaces.origin), _materials.ironwork)
	return mesh if not mesh.is_empty() else null


func instantiate(data: Variant) -> Node3D:
	return (data as TileMesh).instantiate(GeometryInstance3D.GI_MODE_STATIC)
