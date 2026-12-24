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
	var filled: Dictionary[Vector2i, bool] = {}
	for column: int in range(-1, cells + 1):
		for row: int in range(-1, cells + 1):
			var middle: Vector2 = origin + Vector2(column + 0.5, row + 0.5) * spacing
			if (
				_world.bounds().has_point(middle)
				and _world.ground_at(middle) == WorldTypes.Ground.FOREST
				and not _world.is_occupied(middle)
			):
				filled[Vector2i(column, row)] = true
	var builder: SurfaceBuilder = SurfaceBuilder.new()
	for cell: Vector2i in filled:
		if cell.x < 0 or cell.y < 0 or cell.x >= cells or cell.y >= cells:
			continue
		var corners: PackedVector3Array = []
		for offset: Vector2i in [
			Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)
		] as Array[Vector2i]:
			corners.append(_top(origin, Vector2(cell + offset) * spacing, _fullness(filled, cell + offset)))
		_add_top(builder, corners)
		for side: int in 4:
			var step: Vector2i = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)][side]
			if not filled.has(cell + step):
				_add_side(builder, corners[side], corners[(side + 1) % 4], step)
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


## Zum Waldrand hin wird das Kronendach niedriger.
static func _fullness(filled: Dictionary[Vector2i, bool], corner: Vector2i) -> float:
	var share: float = 0.4
	for offset: Vector2i in [
		Vector2i(0, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)
	] as Array[Vector2i]:
		share += 0.15 if filled.has(corner + offset) else 0.0
	return share


func _top(origin: Vector2, local: Vector2, fullness: float) -> Vector3:
	var at: Vector2 = origin + local
	var height: float = _world.height_at(at) + _HEIGHT * fullness + _noise.get_noise_2dv(at) * 5.0
	return Vector3(local.x, height, local.y)


static func _add_top(builder: SurfaceBuilder, corners: PackedVector3Array) -> void:
	var normal: Vector3 = (corners[2] - corners[0]).cross(corners[1] - corners[0]).normalized()
	var first: int = builder.vertices.size()
	for corner: Vector3 in corners:
		builder.add_vertex(corner, normal, Vector2.ZERO, Color.WHITE)
	builder.add_triangle(first, first + 1, first + 2)
	builder.add_triangle(first, first + 2, first + 3)


## Waldrand: von der Krone schräg nach außen bis zum Boden.
static func _add_side(builder: SurfaceBuilder, a: Vector3, b: Vector3, step: Vector2i) -> void:
	var out: Vector3 = Vector3(step.x, 0.0, step.y)
	var low: Vector3 = Vector3.DOWN * (_HEIGHT + 3.0) + out * 2.0
	var first: int = builder.vertices.size()
	var normal: Vector3 = (out + Vector3.UP * 0.3).normalized()
	builder.add_vertex(b, normal, Vector2.ZERO, Color(0, 0, 0.8, 1))
	builder.add_vertex(a, normal, Vector2.ZERO, Color(0, 0, 0.8, 1))
	builder.add_vertex(a + low, normal, Vector2.ZERO, Color(0, 0, 0.1, 1))
	builder.add_vertex(b + low, normal, Vector2.ZERO, Color(0, 0, 0.1, 1))
	builder.add_triangle(first, first + 1, first + 2)
	builder.add_triangle(first, first + 2, first + 3)
