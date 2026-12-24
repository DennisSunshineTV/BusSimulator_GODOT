class_name YardLayer
extends TileLayer
## Decken, Stellplätze und Einfassungen befestigter Höfe sowie die Linien der Spielfelder.

var _world: WorldData
var _index: WorldIndex
var _materials: WorldMaterials


func _init(
	world: WorldData, index: WorldIndex, materials: WorldMaterials, p_radius: float
) -> void:
	_world = world
	_index = index
	_materials = materials
	radius = p_radius
	priority_factor = 0.85


## Flächen einer Kachel ohne Mesh, auch für die Kollision; [code]null[/code] ohne Höfe.
func build_surfaces(tile: Vector2i) -> YardMesher:
	var yards: Array = WorldIndex.items(_index.yards, tile)
	if yards.is_empty():
		return null
	var mesher: YardMesher = YardMesher.new(
		_world.local(), _index.ground_level(tile), WorldStreamer.tile_rect(tile)
	)
	for yard: YardData in yards:
		mesher.add(yard)
	return mesher


func build(tile: Vector2i) -> Variant:
	var mesher: YardMesher = build_surfaces(tile)
	var mesh: ArrayMesh = mesher.to_mesh(_materials) if mesher != null else ArrayMesh.new()
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	var lines: SurfaceBuilder = SurfaceBuilder.new()
	for court: CourtData in WorldIndex.items(_index.courts, tile):
		CourtMesher.add(lines, court, _index, Vector3(corner.x, 0.0, corner.y))
	lines.append_to(mesh, _materials.court_lines)
	return mesh if mesh.get_surface_count() > 0 else null


func instantiate(data: Variant) -> Node3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = data
	node.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	return node
