class_name RoadLayer
extends TileLayer
## Fahrbahnen, Kreuzungen und Brücken. Den Straßenrand zeichnet [RoadsideLayer] in der Nähe.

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
	for surface: WorldTypes.Surface in surfaces.roads:
		surfaces.roads[surface].append_to(mesh, _materials.road(surface))
	for surface: WorldTypes.Surface in surfaces.through:
		surfaces.through[surface].append_to(mesh, _materials.road(surface))
	surfaces.parts[RoadSurfaces.Part.CONCRETE].append_to(mesh, _materials.concrete, true)
	surfaces.parts[RoadSurfaces.Part.METAL].append_to(mesh, _materials.metal)
	return mesh if mesh.get_surface_count() > 0 else null


func instantiate(data: Variant) -> Node3D:
	return create_node(data as ArrayMesh)


static func create_node(mesh: ArrayMesh) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	return node
