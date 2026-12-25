class_name PondMesher
extends RefCounted
## Teiche: eine Wasserfläche, an deren Rand der flache Grund durchscheint, und ringsum das Ufer.

## So weit reicht das Wasser unter die Böschung.
const _OVERLAP: float = 0.2
## Breite des üppigen Uferbewuchses. Dazwischen bleibt das Ufer kurz, sonst sähe man kaum Wasser.
const _LUSH: float = 2.4
const _LUSH_SHARE: float = 0.55

var _target: WaterSurfaces
var _banks: BankMesher
var _tile: Vector2i


func _init(world: WorldData, channels: WaterChannels, target: WaterSurfaces, tile: Vector2i) -> void:
	_target = target
	_banks = BankMesher.new(world, channels, target)
	_tile = tile


## Zeichnet das Ufer innerhalb der Kachel. Das Wasser gehört ganz zur Kachel des ersten Punkts.
func add(pond: BasinData) -> void:
	var outward: PackedVector2Array = pond.outward()
	if WorldStreamer.tile_of(pond.outline[0]) == _tile:
		_add_water(pond, outward)
		_target.beds.append(pond.outline)
	for index: int in pond.outline.size():
		if WorldStreamer.tile_of(pond.outline[index]) != _tile:
			continue
		var next: int = (index + 1) % pond.outline.size()
		var a: BankMesher.Shore = _shore_at(pond, index, outward)
		var b: BankMesher.Shore = _shore_at(pond, next, outward)
		_banks.add(pond, a, b)
		if _is_lush(pond.outline[index]):
			_target.shores.append(PackedVector2Array([
				pond.outline[index], pond.outline[next],
				pond.outline[next] + outward[next] * _LUSH, pond.outline[index] + outward[index] * _LUSH
			]))
		_scatter_stones(a, b)


## Schilf und Seggen stehen in Gruppen von einigen Metern.
static func _is_lush(place: Vector2) -> bool:
	return 0.5 + 0.25 * (sin(place.x * 0.23 + place.y * 0.11) + sin(place.y * 0.31 - place.x * 0.07)) < _LUSH_SHARE


static func _shore_at(pond: BasinData, index: int, outward: PackedVector2Array) -> BankMesher.Shore:
	var place: Vector2 = pond.outline[index]
	var shore: BankMesher.Shore = BankMesher.Shore.new()
	shore.edge = Vector3(place.x, pond.level, place.y)
	shore.outward = Vector3(outward[index].x, 0.0, outward[index].y)
	shore.rise = 0.7 + 0.45 * absf(sin(place.x * 0.19 + place.y * 0.23))
	return shore


## UV.x nennt den Abstand vom Ufer; daraus schließt der Shader auf die Tiefe.
func _add_water(pond: BasinData, outward: PackedVector2Array) -> void:
	const RINGS: Array[float] = [1.1, 3.2]
	const LEAST_GAP: float = 0.7
	var origin: Vector2 = pond.outline[0]
	var points: PackedVector2Array = []
	var shores: PackedFloat32Array = []
	for index: int in pond.outline.size():
		points.append(pond.outline[index] + outward[index] * _OVERLAP - origin)
		shores.append(0.0)
	for ring: float in RINGS:
		for index: int in range(0, pond.outline.size(), 2 if ring > 2.0 else 1):
			var inner: Vector2 = pond.outline[index] - outward[index] * ring
			var distance: float = -pond.distance_to(inner)
			if distance > ring * 0.75 and not _is_near(points, inner - origin, LEAST_GAP):
				points.append(inner - origin)
				shores.append(distance)
	var rim: PackedVector2Array = points.slice(0, pond.outline.size())
	var first: int = _target.water.vertices.size()
	var place: Vector3 = Vector3(origin.x, pond.level, origin.y) - _target.origin
	for number: int in points.size():
		_target.water.add_vertex(
			place + Vector3(points[number].x, 0.0, points[number].y), Vector3.UP, Vector2(shores[number], 0.0),
			Color.BLACK
		)
	var triangles: PackedInt32Array = Geometry2D.triangulate_delaunay(points)
	for corner: int in range(0, triangles.size(), 3):
		var a: Vector2 = points[triangles[corner]]
		var b: Vector2 = points[triangles[corner + 1]]
		var c: Vector2 = points[triangles[corner + 2]]
		if not Geometry2D.is_point_in_polygon((a + b + c) / 3.0, rim):
			continue
		if (b - a).cross(c - a) > 0.0:
			_target.water.add_triangle(first + triangles[corner], first + triangles[corner + 1], first + triangles[corner + 2])
		else:
			_target.water.add_triangle(first + triangles[corner], first + triangles[corner + 2], first + triangles[corner + 1])


static func _is_near(points: PackedVector2Array, place: Vector2, distance: float) -> bool:
	for point: Vector2 in points:
		if point.distance_squared_to(place) < distance * distance:
			return true
	return false


func _scatter_stones(a: BankMesher.Shore, b: BankMesher.Shore) -> void:
	const SHARE: float = 0.4
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = hash(Vector2i((Vector2(a.edge.x, a.edge.z) * 10.0).round()))
	if random.randf() > SHARE:
		return
	var at: Vector3 = a.edge.lerp(b.edge, random.randf()) + a.outward * random.randfn(0.05, 0.2)
	BoulderMesher.add(_target.stones, at - _target.origin, 0.08 + 0.24 * pow(random.randf(), 2.0), random)
