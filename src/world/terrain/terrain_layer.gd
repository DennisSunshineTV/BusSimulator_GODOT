class_name TerrainLayer
extends TileLayer
## Geländekacheln in einer festen Detailstufe.

var _world: WorldData
var _material: Material
## Rasterpunkte der Weltdaten je Meshzelle.
var _stride: int
## Senkrechte Schürze am Kachelrand gegen Lücken zwischen Detailstufen.
var _skirt: float


func _init(world: WorldData, material: Material, stride: int, p_radius: float) -> void:
	_world = world
	_material = material
	_stride = stride
	_skirt = 1.0 + stride
	radius = p_radius
	scales_with_quality = stride < 8


## Gelände einer Kachel ohne Mesh, auch für die Kollision.
func build_surface(tile: Vector2i) -> SurfaceBuilder:
	var origin: Vector2 = WorldStreamer.tile_rect(tile).position
	var bounds: Rect2 = _world.bounds()
	var spacing: float = _world.grid_step * _stride
	var cells: int = roundi(WorldStreamer.TILE_SIZE / spacing)
	var row_size: int = cells + 1
	var first: Vector2i = Vector2i(((origin - _world.grid_origin) / _world.grid_step).round())
	var builder: SurfaceBuilder = SurfaceBuilder.new()
	for row: int in row_size:
		for column: int in row_size:
			var x: int = first.x + column * _stride
			var y: int = first.y + row * _stride
			var normal: Vector3 = Vector3(
				_world.height_at_cell(x - 1, y) - _world.height_at_cell(x + 1, y),
				_world.grid_step * 2.0,
				_world.height_at_cell(x, y - 1) - _world.height_at_cell(x, y + 1)
			).normalized()
			# Am Rand der Welt enden angeschnittene Kacheln genau auf der Grenze.
			var place: Vector2 = (origin + Vector2(column, row) * spacing).clamp(bounds.position, bounds.end)
			var local: Vector2 = place - origin
			var color: Color = Color(0.0, 0.0, 1.0) if _is_open_field(x, y) else Color.BLACK
			builder.add_vertex(Vector3(local.x, _height(x, y), local.y), normal, place, color)
	for row: int in cells:
		for column: int in cells:
			var corner: int = row * row_size + column
			builder.add_triangle(corner, corner + 1, corner + row_size + 1)
			builder.add_triangle(corner, corner + row_size + 1, corner + row_size)
	return builder


func build(tile: Vector2i) -> Variant:
	var builder: SurfaceBuilder = build_surface(tile)
	_add_skirts(builder, roundi(WorldStreamer.TILE_SIZE / (_world.grid_step * _stride)) + 1)
	var mesh: ArrayMesh = ArrayMesh.new()
	builder.append_to(mesh, _material)
	return mesh


func instantiate(data: Variant) -> Node3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = data
	node.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	if _stride > 2:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Ob ringsum nur Acker liegt. Dort darf der Shader das Gelände auf Bestandshöhe heben, ohne
## Straßen zu verschütten.
func _is_open_field(x: int, y: int) -> bool:
	if x < _stride or y < _stride or x >= _world.grid_size.x - _stride or y >= _world.grid_size.y - _stride:
		return false
	var step: int = maxi(1, floori(_stride * 0.5))
	for dy: int in range(-_stride, _stride + 1, step):
		for dx: int in range(-_stride, _stride + 1, step):
			if _world.ground[(y + dy) * _world.grid_size.x + x + dx] != WorldTypes.Ground.FIELD_CROP:
				return false
	return true


## Grobe Stufen nehmen unter Straßen den tiefsten Punkt, damit das Gelände aus der
## Ferne keine Fahrbahn verdeckt.
func _height(x: int, y: int) -> float:
	var height: float = _world.height_at_cell(x, y)
	if _stride == 1:
		return height
	var is_paved: bool = false
	var half: int = maxi(1, floori(_stride * 0.5))
	for dy: int in range(-half, half + 1, maxi(1, floori(half * 0.5))):
		for dx: int in range(-half, half + 1, maxi(1, floori(half * 0.5))):
			var column: int = clampi(x + dx, 0, _world.grid_size.x - 1)
			var row: int = clampi(y + dy, 0, _world.grid_size.y - 1)
			if _world.ground[row * _world.grid_size.x + column] & WorldData.OCCUPIED_BIT:
				height = minf(height, _world.height_at_cell(column, row))
				is_paved = true
	# Zusätzlicher Abstand, weil große Dreiecke zwischen den Punkten höher liegen können.
	return height - minf(_stride * 0.2, 1.0) if is_paved else height


func _add_skirts(builder: SurfaceBuilder, row_size: int) -> void:
	var last: int = row_size - 1
	for step: int in last:
		_add_skirt(builder, step + 1, step)
		_add_skirt(builder, last * row_size + step, last * row_size + step + 1)
		_add_skirt(builder, step * row_size, (step + 1) * row_size)
		_add_skirt(builder, (step + 1) * row_size + last, step * row_size + last)


func _add_skirt(builder: SurfaceBuilder, a: int, b: int) -> void:
	var down: Vector3 = Vector3.DOWN * _skirt
	var c: int = builder.add_vertex(
		builder.vertices[b] + down, builder.normals[b], builder.uvs[b], Color.BLACK
	)
	var d: int = builder.add_vertex(
		builder.vertices[a] + down, builder.normals[a], builder.uvs[a], Color.BLACK
	)
	builder.add_triangle(a, b, c)
	builder.add_triangle(a, c, d)
