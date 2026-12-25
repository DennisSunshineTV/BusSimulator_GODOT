class_name SurroundingsForests
extends RefCounted
## Kronendach der Wälder hinter dem Streifen, in dem einzelne Bäume stehen ([OutskirtsBuilder]), in
## quadratischen Stücken.

const PIECE: float = 2400.0
## Bis zu diesem Abstand vom Spielgebiet sind die Felder klein.
const _FINE_REACH: float = 1600.0
const _FINE: float = 20.0
const _COARSE: float = 40.0
const _HEIGHT: float = 15.0
const _BUMPS: float = 4.0

var _ground: GroundBuilder
var _relief: SurroundingsRelief
var _noise: FastNoiseLite = FastNoiseLite.new()


func _init(ground: GroundBuilder, relief: SurroundingsRelief) -> void:
	_ground = ground
	_relief = relief
	_noise.seed = 311
	_noise.frequency = 1.0 / 45.0


func create_meshes() -> Array[ArrayMesh]:
	var result: Array[ArrayMesh] = []
	var count: Vector2i = Vector2i((_relief.area.size / PIECE).ceil())
	for row: int in count.y:
		for column: int in count.x:
			var piece: Rect2 = Rect2(
				_relief.area.position + Vector2(column, row) * PIECE, Vector2(PIECE, PIECE)
			)
			var net: SurroundingsNet = _build(piece)
			if not net.is_empty():
				result.append(net.create_mesh())
	return result


func _build(piece: Rect2) -> SurroundingsNet:
	var net: SurroundingsNet = SurroundingsNet.new()
	var gap: Rect2 = _relief.bounds.grow(_FINE_REACH)
	if not piece.intersects(_relief.bounds.grow(SurroundingsRelief.FOREST_REACH)):
		return net
	var step: float = _FINE if piece.intersects(gap) else _COARSE
	var cells: int = roundi(PIECE / step)
	var width: int = cells + 2
	var filled: PackedByteArray = _find_forest(piece.position, step, width)
	if not filled.has(1):
		return net
	var tops: PackedInt32Array = _add_tops(net, piece.position, step, cells, filled)
	for row: int in cells:
		for column: int in cells:
			var cell: int = (row + 1) * width + column + 1
			if filled[cell] == 0:
				continue
			var corner: int = row * (cells + 1) + column
			var a: int = tops[corner]
			var b: int = tops[corner + 1]
			var c: int = tops[corner + cells + 2]
			var d: int = tops[corner + cells + 1]
			net.add_upward(a, b, c)
			net.add_upward(a, c, d)
			if filled[cell - width] == 0:
				_add_side(net, a, b, Vector3.FORWARD)
			if filled[cell + 1] == 0:
				_add_side(net, b, c, Vector3.RIGHT)
			if filled[cell + width] == 0:
				_add_side(net, c, d, Vector3.BACK)
			if filled[cell - 1] == 0:
				_add_side(net, d, a, Vector3.LEFT)
	return net


## 1 für jedes bewaldete Feld in diesem Bereich, samt einem Rand ringsum.
func _find_forest(start: Vector2, step: float, width: int) -> PackedByteArray:
	var outskirts: Rect2 = _relief.bounds.grow(OutskirtsBuilder.WIDTH)
	var result: PackedByteArray = []
	result.resize(width * width)
	for row: int in width:
		for column: int in width:
			var middle: Vector2 = start + (Vector2(column, row) - Vector2(0.5, 0.5)) * step
			if (
				not outskirts.has_point(middle)
				and _relief.distance_from_world(middle) < SurroundingsRelief.FOREST_REACH
				and _ground.ground_type_at(middle) == WorldTypes.Ground.FOREST
			):
				result[row * width + column] = 1
	return result


## Legt die Kronen an allen Feldecken an, die an Wald grenzen; zum Waldrand hin sind sie niedriger.
func _add_tops(
	net: SurroundingsNet, start: Vector2, step: float, cells: int, filled: PackedByteArray
) -> PackedInt32Array:
	var width: int = cells + 2
	var result: PackedInt32Array = []
	result.resize((cells + 1) * (cells + 1))
	result.fill(-1)
	var heights: PackedFloat32Array = []
	heights.resize(result.size())
	for row: int in cells + 1:
		for column: int in cells + 1:
			var cell: int = row * width + column
			var wooded: int = filled[cell] + filled[cell + 1] + filled[cell + width] + filled[cell + width + 1]
			if wooded == 0:
				continue
			var flat: Vector2 = start + Vector2(column, row) * step
			var height: float = (
				_relief.height_at(flat) + _HEIGHT * (0.4 + 0.15 * wooded) + _noise.get_noise_2dv(flat) * _BUMPS
			)
			var corner: int = row * (cells + 1) + column
			heights[corner] = height
			result[corner] = net.add_colored(Vector3(flat.x, height, flat.y), Vector3.UP, Color.WHITE)
	for row: int in cells + 1:
		for column: int in cells + 1:
			var corner: int = row * (cells + 1) + column
			if result[corner] >= 0:
				net.normals[result[corner]] = Vector3(
					_near(heights, result, corner, column > 0, -1)
					- _near(heights, result, corner, column < cells, 1),
					step * 2.0,
					_near(heights, result, corner, row > 0, -cells - 1)
					- _near(heights, result, corner, row < cells, cells + 1)
				).normalized()
	return result


static func _near(
	heights: PackedFloat32Array, tops: PackedInt32Array, corner: int, exists: bool, offset: int
) -> float:
	return heights[corner + offset if exists and tops[corner + offset] >= 0 else corner]


## Waldrand: von der Krone schräg nach außen bis zum Boden.
static func _add_side(net: SurroundingsNet, a: int, b: int, out: Vector3) -> void:
	const TOP: Color = Color(0.0, 0.0, 0.8)
	const FOOT: Color = Color(0.0, 0.0, 0.1)
	var low: Vector3 = Vector3.DOWN * (_HEIGHT + 3.0) + out * 2.0
	var normal: Vector3 = (out + Vector3.UP * 0.3).normalized()
	var first: int = net.add_colored(net.points[b], normal, TOP)
	net.add_colored(net.points[a], normal, TOP)
	net.add_colored(net.points[a] + low, normal, FOOT)
	net.add_colored(net.points[b] + low, normal, FOOT)
	net.add_triangle(first, first + 1, first + 2)
	net.add_triangle(first, first + 2, first + 3)
