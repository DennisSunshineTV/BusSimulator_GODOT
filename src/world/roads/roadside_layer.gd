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
	var mesh: ArrayMesh = ArrayMesh.new()
	for walk: int in RoadSurfaces.WALKS.size():
		surfaces.parts[RoadSurfaces.WALKS[walk]].append_to(mesh, _materials.walks[walk], true)
	surfaces.parts[RoadSurfaces.Part.STONE].append_to(mesh, _materials.stonework)
	surfaces.parts[RoadSurfaces.Part.VERGE].append_to(mesh, _materials.terrain)
	Ironwork.plan(_index, tile).to_mesh(surfaces.origin).append_to(mesh, _materials.ironwork)
	return mesh if mesh.get_surface_count() > 0 else null


func instantiate(data: Variant) -> Node3D:
	return RoadLayer.create_node(data as ArrayMesh)
