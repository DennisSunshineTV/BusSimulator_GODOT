class_name TerrainLayer
extends TileLayer
## Geländekacheln in einer festen Detailstufe.

var _world: WorldData
var _material: ShaderMaterial
## Rasterpunkte der Weltdaten je Meshzelle.
var _stride: int
## Senkrechte Schürze am Kachelrand gegen Lücken zwischen Detailstufen.
var _skirt: float


func _init(world: WorldData, material: ShaderMaterial, stride: int, p_radius: float) -> void:
	_world = world
	_material = material
	_stride = stride
	_skirt = 1.0 + stride
	radius = p_radius
	scales_with_quality = stride < 8


## Gelände einer Kachel ohne Mesh, auch für die Kollision.
func build_surface(tile: Vector2i) -> SurfaceBuilder:
	var builder: SurfaceBuilder = SurfaceBuilder.new()
	_add_surface(builder, tile, WorldStreamer.tile_rect(tile).position)
	return builder


## [param start] ist der Nullpunkt des Meshes.
func _add_surface(builder: SurfaceBuilder, tile: Vector2i, start: Vector2) -> void:
	var origin: Vector2 = WorldStreamer.tile_rect(tile).position
	var bounds: Rect2 = _world.bounds()
	var step: float = _world.grid_step
	var last: Vector2i = _world.grid_size - Vector2i.ONE
	var width: int = _world.grid_size.x
	# Lokales Feld statt vieler Aufrufe am geteilten Objekt, die andere Threads aufhielten.
	var heights: PackedByteArray = _world.heights
	var row_size: int = roundi(WorldStreamer.TILE_SIZE / (step * _stride)) + 1
	var first: Vector2i = Vector2i(((origin - _world.grid_origin) / step).round())
	var open: PackedFloat32Array = _find_open_fields(first, row_size)
	var tops: PackedFloat32Array = _find_heights(first, row_size)
	var base: int = builder.vertices.size()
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
				Vector3(place.x - start.x, tops[number], place.y - start.y), normal, place,
				Color(0.0, 0.0, open[number])
			)
	for row: int in row_size - 1:
		for column: int in row_size - 1:
			var corner: int = base + row * row_size + column
			builder.add_triangle(corner, corner + 1, corner + row_size + 1)
			builder.add_triangle(corner, corner + row_size + 1, corner + row_size)


func extend(
	surfaces: Dictionary[ShaderMaterial, SurfaceBuilder], tile: Vector2i, origin: Vector2
) -> void:
	if not surfaces.has(_material):
		surfaces[_material] = SurfaceBuilder.new()
	_add_with_skirts(surfaces[_material], tile, origin)


func build(tile: Vector2i) -> Variant:
	var builder: SurfaceBuilder = SurfaceBuilder.new()
	_add_with_skirts(builder, tile, WorldStreamer.tile_rect(tile).position)
	var mesh: ArrayMesh = ArrayMesh.new()
	builder.append_to(mesh, _material)
	return mesh


func instantiate(data: Variant) -> Node3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = data
	node.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	if _stride == 1:
		node.add_to_group(InteriorCuts.GROUP)
	return node


## Wie weit der Shader das Gelände auf Bestandshöhe heben darf: vom Rand eines Ackers nach innen
## bis 1 ansteigend. Gehoben wird nur, wo ringsum Acker liegt, sonst verschüttete er Straßen.
## Der gleichmäßige Anstieg hält auch schräge Ränder gerade, die das Raster sonst zackig abbildet.
func _find_open_fields(first: Vector2i, row_size: int) -> PackedFloat32Array:
	var step: int = maxi(1, floori(_stride * 0.5))
	var beside: int = floori(_stride / float(step))
	var reach: int = beside + 2
	var side: int = (row_size - 1) * beside + reach * 2 + 1
	var sums: PackedInt32Array = _count_crops(first - Vector2i(reach, reach) * step, side, step)
	var result: PackedFloat32Array = []
	result.resize(row_size * row_size)
	if sums[-1] == 0:
		return result
	var extent: int = reach * 2 + 1
	var least: float = (reach + beside) / float(extent)
	for row: int in row_size:
		for column: int in row_size:
			var corner: int = row * beside * (side + 1) + column * beside
			var inner: int = corner + 2 * (side + 1) + 2
			if _sum_in(sums, inner, beside * 2 + 1, side + 1) < (beside * 2 + 1) * (beside * 2 + 1):
				continue
			var share: float = _sum_in(sums, corner, extent, side + 1) / float(extent * extent)
			result[row * row_size + column] = clampf((share - least) / (1.0 - least), 0.0, 1.0)
	return result


## Summentafel über Rasterpunkte mit Acker: Jeder Eintrag zählt alle Punkte links oberhalb.
func _count_crops(first: Vector2i, side: int, step: int) -> PackedInt32Array:
	var ground: PackedByteArray = _world.ground
	var size: Vector2i = _world.grid_size
	var sums: PackedInt32Array = []
	sums.resize((side + 1) * (side + 1))
	for row: int in side:
		var y: int = first.y + row * step
		var line: int = 0
		var entry: int = (row + 1) * (side + 1) + 1
		for column: int in side:
			var x: int = first.x + column * step
			if x >= 0 and y >= 0 and x < size.x and y < size.y:
				line += 1 if ground[y * size.x + x] == WorldTypes.Ground.FIELD_CROP else 0
			sums[entry + column] = sums[entry + column - side - 1] + line
	return sums


static func _sum_in(sums: PackedInt32Array, corner: int, extent: int, width: int) -> int:
	var below: int = corner + extent * width
	return sums[below + extent] - sums[below] - sums[corner + extent] + sums[corner]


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


func _add_with_skirts(builder: SurfaceBuilder, tile: Vector2i, start: Vector2) -> void:
	var base: int = builder.vertices.size()
	_add_surface(builder, tile, start)
	var last: int = roundi(WorldStreamer.TILE_SIZE / (_world.grid_step * _stride))
	var row_size: int = last + 1
	for step: int in last:
		_add_skirt(builder, base + step + 1, base + step)
		_add_skirt(builder, base + last * row_size + step, base + last * row_size + step + 1)
		_add_skirt(builder, base + step * row_size, base + (step + 1) * row_size)
		_add_skirt(builder, base + (step + 1) * row_size + last, base + step * row_size + last)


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
