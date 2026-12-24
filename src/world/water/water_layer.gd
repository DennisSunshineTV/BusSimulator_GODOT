class_name WaterLayer
extends TileLayer
## Wasseroberflächen von Bächen und Teichen.

const _STREAM_DEPTH: float = 0.18

var _world: WorldData
var _index: WorldIndex
var _material: Material


func _init(world: WorldData, index: WorldIndex, material: Material, p_radius: float) -> void:
	_world = world
	_index = index
	_material = material
	radius = p_radius


func build(tile: Vector2i) -> Variant:
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	var origin: Vector3 = Vector3(corner.x, 0.0, corner.y)
	var builder: SurfaceBuilder = SurfaceBuilder.new()
	for area: PackedVector3Array in WorldIndex.items(_index.water, tile):
		_add_pond(builder, area, origin)
	for entry: Array in WorldIndex.items(_index.lines, tile):
		var line: LinearFeature = entry[0]
		var step: int = entry[1]
		if line.kind == WorldTypes.LineKind.STREAM:
			_add_stream(builder, line, step, origin)
	if builder.is_empty():
		return null
	var mesh: ArrayMesh = ArrayMesh.new()
	builder.append_to(mesh, _material)
	return mesh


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


func _add_stream(
	builder: SurfaceBuilder, line: LinearFeature, step: int, origin: Vector3
) -> void:
	var a: Vector3 = line.points[step]
	var b: Vector3 = line.points[step + 1]
	var length: float = Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
	if length < 0.05:
		return
	var parts: int = maxi(1, ceili(length / 4.0))
	var half: float = clampf(line.width, 1.0, 6.0) * 0.5
	var side_a: Vector3 = _side_at(line, step) * half
	var side_b: Vector3 = _side_at(line, step + 1) * half
	var first: int = builder.vertices.size()
	for part: int in parts + 1:
		var share: float = part / float(parts)
		var place: Vector3 = a.lerp(b, share)
		var side: Vector3 = side_a.lerp(side_b, share)
		var level: float = _world.height_at(Vector2(place.x, place.z)) + _STREAM_DEPTH
		for edge: float in [-1.0, 1.0] as Array[float]:
			var at: Vector3 = place + side * edge
			builder.add_vertex(
				Vector3(at.x, level, at.z) - origin, Vector3.UP,
				Vector2(edge * half, length * share), Color(1.0, 0.0, 0.0)
			)
	for part: int in parts:
		var index: int = first + part * 2
		builder.add_triangle(index + 2, index + 3, index + 1)
		builder.add_triangle(index + 2, index + 1, index)


static func _side_at(line: LinearFeature, number: int) -> Vector3:
	var last: int = line.points.size() - 1
	var along: Vector3 = line.points[mini(number + 1, last)] - line.points[maxi(number - 1, 0)]
	along.y = 0.0
	return along.cross(Vector3.UP).normalized()
