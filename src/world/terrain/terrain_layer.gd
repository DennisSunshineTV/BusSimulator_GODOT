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
	var step: float = _world.grid_step
	var last: Vector2i = _world.grid_size - Vector2i.ONE
	var width: int = _world.grid_size.x
	# Lokales Feld statt vieler Aufrufe am geteilten Objekt, die andere Threads aufhielten.
	var heights: PackedByteArray = _world.heights
	var row_size: int = roundi(WorldStreamer.TILE_SIZE / (step * _stride)) + 1
	var first: Vector2i = Vector2i(((origin - _world.grid_origin) / step).round())
	var open: PackedByteArray = _find_open_fields(first, row_size)
	var tops: PackedFloat32Array = _find_heights(first, row_size)
	var builder: SurfaceBuilder = SurfaceBuilder.new()
	for row: int in row_size:
		var y: int = first.y + row * _stride
		var line: int = clampi(y, 0, last.y) * width
		var above: int = clampi(y - 1, 0, last.y) * width
		var below: int = clampi(y + 1, 0, last.y) * width
		for column: int in row_size:
			var x: int = first.x + column * _stride
			var inside: int = clampi(x, 0, last.x)
			# Höhen in Zentimetern, deshalb auch die Rasterweite.
			var normal: Vector3 = Vector3(
				heights.decode_u16((line + clampi(x - 1, 0, last.x)) * 2)
				- heights.decode_u16((line + clampi(x + 1, 0, last.x)) * 2),
				step * 200.0,
				heights.decode_u16((above + inside) * 2) - heights.decode_u16((below + inside) * 2)
			).normalized()
			# Am Rand der Welt enden angeschnittene Kacheln genau auf der Grenze.
			var place: Vector2 = (origin + Vector2(column, row) * step * _stride).clamp(
				bounds.position, bounds.end
			)
			var number: int = row * row_size + column
			builder.add_vertex(
				Vector3(place.x - origin.x, tops[number], place.y - origin.y), normal, place,
				Color(0.0, 0.0, open[number])
			)
	for row: int in row_size - 1:
		for column: int in row_size - 1:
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


## 1 für jeden Punkt, um den ringsum nur Acker liegt. Dort darf der Shader das Gelände auf
## Bestandshöhe heben, ohne Straßen zu verschütten.
func _find_open_fields(first: Vector2i, row_size: int) -> PackedByteArray:
	var ground: PackedByteArray = _world.ground
	var width: int = _world.grid_size.x
	var step: int = maxi(1, floori(_stride * 0.5))
	var result: PackedByteArray = []
	result.resize(row_size * row_size)
	for row: int in row_size:
		var y: int = first.y + row * _stride
		if y < _stride or y >= _world.grid_size.y - _stride:
			continue
		for column: int in row_size:
			var x: int = first.x + column * _stride
			if x < _stride or x >= width - _stride:
				continue
			var is_open: bool = ground[y * width + x] == WorldTypes.Ground.FIELD_CROP
			for near_y: int in range(y - _stride, y + _stride + 1, step):
				if not is_open:
					break
				for near_x: int in range(x - _stride, x + _stride + 1, step):
					if ground[near_y * width + near_x] != WorldTypes.Ground.FIELD_CROP:
						is_open = false
						break
			if is_open:
				result[row * row_size + column] = 1
	return result


## Höhe aller Punkte. Grobe Stufen nehmen unter Straßen den tiefsten Punkt, damit das Gelände
## aus der Ferne keine Fahrbahn verdeckt.
func _find_heights(first: Vector2i, row_size: int) -> PackedFloat32Array:
	var heights: PackedByteArray = _world.heights
	var ground: PackedByteArray = _world.ground
	var width: int = _world.grid_size.x
	var last: Vector2i = _world.grid_size - Vector2i.ONE
	var half: int = maxi(1, floori(_stride * 0.5))
	var step: int = maxi(1, floori(half * 0.5))
	# Zusätzlicher Abstand, weil große Dreiecke zwischen den Punkten höher liegen können.
	var gap: float = minf(_stride * 0.2, 1.0)
	var result: PackedFloat32Array = []
	for row: int in row_size:
		var y: int = first.y + row * _stride
		for column: int in row_size:
			var x: int = first.x + column * _stride
			var lowest: int = heights.decode_u16(
				(clampi(y, 0, last.y) * width + clampi(x, 0, last.x)) * 2
			)
			var is_paved: bool = false
			if _stride > 1:
				for near_y: int in range(y - half, y + half + 1, step):
					var line: int = clampi(near_y, 0, last.y) * width
					for near_x: int in range(x - half, x + half + 1, step):
						var cell: int = line + clampi(near_x, 0, last.x)
						if ground[cell] & WorldData.OCCUPIED_BIT:
							lowest = mini(lowest, heights.decode_u16(cell * 2))
							is_paved = true
			var height: float = _world.height_base + lowest * 0.01
			result.append(height - gap if is_paved else height)
	return result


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
