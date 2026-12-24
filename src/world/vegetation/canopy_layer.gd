class_name CanopyLayer
extends TileLayer
## Geschlossenes Kronendach für Wälder jenseits der Einzelbäume.

const _STRIDE: int = 2
const _HEIGHT: float = 15.0

var _world: WorldData
var _material: Material
var _noise: FastNoiseLite = FastNoiseLite.new()


func _init(world: WorldData, material: Material, p_radius: float) -> void:
	_world = world
	_material = material
	_noise.seed = 311
	_noise.frequency = 1.0 / 22.0
	radius = p_radius
	scales_with_quality = false
	priority_factor = 1.1


func build(tile: Vector2i) -> Variant:
	var origin: Vector2 = WorldStreamer.tile_rect(tile).position
	var spacing: float = _world.grid_step * _STRIDE
	var cells: int = roundi(WorldStreamer.TILE_SIZE / spacing)
	var first: Vector2i = Vector2i(((origin - _world.grid_origin) / _world.grid_step).round())
	var filled: PackedByteArray = _find_forest(first, cells)
	if not filled.has(1):
		return null
	var tops: PackedVector3Array = _find_tops(first, cells, filled)
	var width: int = cells + 2
	var builder: SurfaceBuilder = SurfaceBuilder.new()
	for row: int in cells:
		for column: int in cells:
			var cell: int = (row + 1) * width + column + 1
			if filled[cell] == 0:
				continue
			var corner: int = row * (cells + 1) + column
			var corners: PackedVector3Array = [
				tops[corner], tops[corner + 1], tops[corner + cells + 2], tops[corner + cells + 1]
			]
			_add_top(builder, corners)
			if filled[cell - width] == 0:
				_add_side(builder, corners[0], corners[1], Vector3.FORWARD)
			if filled[cell + 1] == 0:
				_add_side(builder, corners[1], corners[2], Vector3.RIGHT)
			if filled[cell + width] == 0:
				_add_side(builder, corners[2], corners[3], Vector3.BACK)
			if filled[cell - 1] == 0:
				_add_side(builder, corners[3], corners[0], Vector3.LEFT)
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


## 1 für jedes bewaldete Feld, samt einem Rand aus den Nachbarkacheln.
func _find_forest(first: Vector2i, cells: int) -> PackedByteArray:
	var ground: PackedByteArray = _world.ground
	var size: Vector2i = _world.grid_size
	var result: PackedByteArray = []
	result.resize((cells + 2) * (cells + 2))
	for row: int in cells + 2:
		# Mitte des Felds im Raster der Weltkarte.
		var y: int = first.y + (row - 1) * _STRIDE + 1
		if y < 0 or y >= size.y - 1:
			continue
		for column: int in cells + 2:
			var x: int = first.x + (column - 1) * _STRIDE + 1
			if x >= 0 and x < size.x - 1 and ground[y * size.x + x] == WorldTypes.Ground.FOREST:
				result[row * (cells + 2) + column] = 1
	return result


## Kronenhöhe an allen Feldecken, die an Wald grenzen. Zum Waldrand hin wird sie niedriger.
func _find_tops(first: Vector2i, cells: int, filled: PackedByteArray) -> PackedVector3Array:
	var heights: PackedByteArray = _world.heights
	var last: Vector2i = _world.grid_size - Vector2i.ONE
	var width: int = cells + 2
	var result: PackedVector3Array = []
	result.resize((cells + 1) * (cells + 1))
	for row: int in cells + 1:
		var y: int = clampi(first.y + row * _STRIDE, 0, last.y)
		for column: int in cells + 1:
			var cell: int = row * width + column
			var wooded: int = filled[cell] + filled[cell + 1] + filled[cell + width] + filled[cell + width + 1]
			if wooded == 0:
				continue
			var x: int = clampi(first.x + column * _STRIDE, 0, last.x)
			var ground: float = _world.height_base + heights.decode_u16((y * (last.x + 1) + x) * 2) * 0.01
			var local: Vector2 = Vector2(column, row) * _world.grid_step * _STRIDE
			var bump: float = _noise.get_noise_2dv(_world.grid_origin + Vector2(first) * _world.grid_step + local) * 5.0
			result[row * (cells + 1) + column] = Vector3(
				local.x, ground + _HEIGHT * (0.4 + 0.15 * wooded) + bump, local.y
			)
	return result


static func _add_top(builder: SurfaceBuilder, corners: PackedVector3Array) -> void:
	var normal: Vector3 = (corners[2] - corners[0]).cross(corners[1] - corners[0]).normalized()
	var first: int = builder.vertices.size()
	for corner: Vector3 in corners:
		builder.add_vertex(corner, normal, Vector2.ZERO, Color.WHITE)
	builder.add_triangle(first, first + 1, first + 2)
	builder.add_triangle(first, first + 2, first + 3)


## Waldrand: von der Krone schräg nach außen bis zum Boden.
static func _add_side(builder: SurfaceBuilder, a: Vector3, b: Vector3, out: Vector3) -> void:
	var low: Vector3 = Vector3.DOWN * (_HEIGHT + 3.0) + out * 2.0
	var first: int = builder.vertices.size()
	var normal: Vector3 = (out + Vector3.UP * 0.3).normalized()
	builder.add_vertex(b, normal, Vector2.ZERO, Color(0, 0, 0.8, 1))
	builder.add_vertex(a, normal, Vector2.ZERO, Color(0, 0, 0.8, 1))
	builder.add_vertex(a + low, normal, Vector2.ZERO, Color(0, 0, 0.1, 1))
	builder.add_vertex(b + low, normal, Vector2.ZERO, Color(0, 0, 0.1, 1))
	builder.add_triangle(first, first + 1, first + 2)
	builder.add_triangle(first, first + 2, first + 3)
