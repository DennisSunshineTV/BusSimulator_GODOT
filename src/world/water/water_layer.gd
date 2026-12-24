class_name WaterLayer
extends TileLayer
## Teiche und Bäche mit ihren Ufern, Steinen und Durchlässen.

var _index: WorldIndex
var _materials: WorldMaterials


func _init(index: WorldIndex, materials: WorldMaterials, p_radius: float) -> void:
	_index = index
	_materials = materials
	radius = p_radius


func build(tile: Vector2i) -> Variant:
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	var origin: Vector3 = Vector3(corner.x, 0.0, corner.y)
	var ponds: SurfaceBuilder = SurfaceBuilder.new()
	for area: PackedVector3Array in WorldIndex.items(_index.water, tile):
		_add_pond(ponds, area, origin)
	var streams: StreamSurfaces = _index.stream_surfaces(tile)
	var mesh: ArrayMesh = ArrayMesh.new()
	ponds.append_to(mesh, _materials.water)
	streams.water.append_to(mesh, _materials.water)
	streams.banks.append_to(mesh, _materials.terrain)
	streams.stones.append_to(mesh, _materials.boulder)
	streams.walls.append_to(mesh, _materials.concrete)
	streams.pipes.append_to(mesh, _materials.paint)
	return mesh if mesh.get_surface_count() > 0 else null


func instantiate(data: Variant) -> Node3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = data
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _add_pond(builder: SurfaceBuilder, area: PackedVector3Array, origin: Vector3) -> void:
	var flat: PackedVector2Array = []
	for point: Vector3 in area:
		flat.append(Vector2(point.x, -point.z))
	builder.add_polygon(
		flat, Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3.UP * area[0].y - origin),
		Color.BLACK
	)
