class_name SurroundingsRelief
extends RefCounted
## Gelände des Umlands. Drei Ringe um das Spielgebiet werden nach außen gröber. Der innerste
## schließt mit einem Kragen genau an den Rand der Spielwelt an.


## Rechteckiger Ring mit einem Loch, in Rasterschritten.
class Ring:
	extends RefCounted
	var outer: Rect2i
	var inner: Rect2i
	var stride: int


const STEP: float = 40.0
## So viele Rasterschritte reichen die Ringe über das Spielgebiet hinaus, und ihre Maschenweite.
const _REACHES: Array[Vector2i] = [Vector2i(30, 1), Vector2i(102, 2), Vector2i(242, 7)]
## Bis hier stehen Wälder als eigenes Kronendach; dahinter wölbt sich das Gelände selbst auf.
const FOREST_REACH: float = 4080.0
## In diesem Abstand vom Spielgebiet geht dessen Gelände in das Höhenmodell über.
const _MEETING: float = 240.0
const _PIECE: int = 64

var bounds: Rect2
var area: Rect2

var _world: WorldData
var _origin: Vector2
var _size: Vector2i
var _heights: PackedFloat32Array = []
var _rings: Array[Ring] = []


static func area_around(world_bounds: Rect2) -> Rect2:
	return world_bounds.grow(_REACHES[-1].x * STEP)


func _init(
	world: WorldData, dem: GeoTiff, projection: GeoProjection, forests: Array[OsmExtract.Area]
) -> void:
	_world = world
	bounds = world.bounds()
	area = area_around(bounds)
	_origin = area.position
	_size = Vector2i((area.size / STEP).round()) + Vector2i.ONE
	var inner: Rect2i = Rect2i(
		Vector2i(((bounds.position - _origin) / STEP).round()), Vector2i((bounds.size / STEP).round())
	)
	var hole: Rect2i = inner
	for reach: Vector2i in _REACHES:
		var ring: Ring = Ring.new()
		ring.inner = hole
		ring.outer = inner.grow(reach.x)
		ring.stride = reach.y
		hole = ring.outer
		_rings.append(ring)
	_sample(dem, projection, forests)


## Nahe Wälder verlieren ihre Kronen, ferne behalten sie als Wölbung.
func _sample(
	dem: GeoTiff, projection: GeoProjection, forests: Array[OsmExtract.Area]
) -> void:
	const FADE: float = 280.0
	var near_area: Rect2 = bounds.grow(FOREST_REACH + FADE)
	var near: ElevationModel = ElevationModel.new(dem, projection, near_area, STEP)
	near.remove_buildings()
	near.remove_forest_canopy(forests)
	_heights.resize(_size.x * _size.y)
	for row: int in _size.y:
		for column: int in _size.x:
			var place: Vector2 = _origin + Vector2(column, row) * STEP
			var away: float = distance_from_world(place)
			var share: float = smoothstep(FOREST_REACH, FOREST_REACH + FADE, away)
			var height: float = 0.0
			if share < 1.0:
				height += near.height_at(place) * (1.0 - share)
			if share > 0.0:
				var geographic: Vector2 = projection.unproject(place)
				height += dem.sample(geographic.x, geographic.y) * share
			_heights[row * _size.x + column] = height
	for row: int in _size.y:
		for column: int in _size.x:
			var place: Vector2 = _origin + Vector2(column, row) * STEP
			var away: float = distance_from_world(place)
			if away > 0.0 and away < _MEETING:
				var edge: Vector2 = place.clamp(bounds.position, bounds.end)
				var gap: float = _world.height_at(edge) - near.height_at(edge)
				_heights[row * _size.x + column] += gap * smoothstep(_MEETING, 0.0, away)


func is_inside(place: Vector2) -> bool:
	return bounds.has_point(place)


func distance_from_world(place: Vector2) -> float:
	return place.distance_to(place.clamp(bounds.position, bounds.end))


## Bettet eine Straße ein, die mit der Höhe [param level] aus dem Spielgebiet kommt und danach
## allmählich zum Gelände übergeht. [param course] beginnt am Rand.
func embed_road(course: PackedVector2Array, level: float) -> void:
	const LENGTH: float = 260.0
	const FLAT: float = 44.0
	const FADE: float = 100.0
	var before: PackedFloat32Array = _heights.duplicate()
	var along: float = 0.0
	var nearest: Dictionary[int, Vector2] = {}
	for index: int in range(1, course.size()):
		var a: Vector2 = course[index - 1]
		var b: Vector2 = course[index]
		var length: float = a.distance_to(b)
		var low: Vector2i = Vector2i(((a.min(b) - Vector2(FADE, FADE) - _origin) / STEP).ceil())
		var high: Vector2i = Vector2i(((a.max(b) + Vector2(FADE, FADE) - _origin) / STEP).floor())
		for row: int in range(low.y, high.y + 1):
			for column: int in range(low.x, high.x + 1):
				var place: Vector2 = _origin + Vector2(column, row) * STEP
				var hit: Vector2 = Geometry2D.get_closest_point_to_segment(place, a, b)
				var away: float = place.distance_to(hit)
				var cell: int = row * _size.x + column
				if away < FADE and away < nearest.get(cell, Vector2(INF, 0.0)).x:
					nearest[cell] = Vector2(away, along + a.distance_to(hit))
		along += length
		if along > LENGTH:
			break
	for cell: int in nearest:
		var share: float = smoothstep(FADE, FLAT, nearest[cell].x) * smoothstep(LENGTH, LENGTH * 0.3, nearest[cell].y)
		_heights[cell] = lerpf(before[cell], level, share)


## Höhe des Meshes, bei Bedarf auch innerhalb des Spielgebiets.
func height_at(place: Vector2) -> float:
	if bounds.has_point(place):
		return _world.surface_height_at(place)
	var local: Vector2 = (place - _origin) / STEP
	for ring: Ring in _rings:
		if not Rect2(ring.outer).has_point(local):
			continue
		if ring == _rings[0] and _is_in_collar(local, ring.inner):
			return _collar_height(place, local, ring)
		var cell: Vector2 = (local - Vector2(ring.outer.position)) / ring.stride
		var corner: Vector2i = Vector2i(cell.floor())
		var part: Vector2 = cell - Vector2(corner)
		var near: Vector2i = ring.outer.position + corner * ring.stride
		var a: float = node_height(ring, near)
		var c: float = node_height(ring, near + Vector2i.ONE * ring.stride)
		if part.x > part.y:
			var b: float = node_height(ring, near + Vector2i(ring.stride, 0))
			return a + (b - a) * part.x + (c - b) * part.y
		var d: float = node_height(ring, near + Vector2i(0, ring.stride))
		return a + (d - a) * part.y + (c - d) * part.x
	return _heights[0]


## Am Außenrand eines Rings gilt die gröbere Kante des nächsten, sonst klafften dort Lücken.
func node_height(ring: Ring, node: Vector2i) -> float:
	var next: int = _rings.find(ring) + 1
	if next < _rings.size():
		var stride: int = _rings[next].stride
		var start: Vector2i = ring.outer.position
		for axis: int in 2:
			if node[axis] != start[axis] and node[axis] != ring.outer.end[axis]:
				continue
			var along: int = 1 - axis
			var before: Vector2i = node
			before[along] = start[along] + floori((node[along] - start[along]) / float(stride)) * stride
			var share: float = (node[along] - before[along]) / float(stride)
			if share > 0.0:
				var after: Vector2i = before
				after[along] += stride
				return lerpf(_raw(before), _raw(after), share)
	return _raw(node)


func _raw(node: Vector2i) -> float:
	var cell: Vector2i = node.clamp(Vector2i.ZERO, _size - Vector2i.ONE)
	return _heights[cell.y * _size.x + cell.x]


## Ob die Stelle im Streifen von einem Rasterschritt neben dem Spielgebiet liegt; die Ecken
## gehören nicht dazu.
static func _is_in_collar(local: Vector2, inner: Rect2i) -> bool:
	var beside_x: bool = local.x > inner.position.x and local.x < inner.end.x
	var beside_y: bool = local.y > inner.position.y and local.y < inner.end.y
	return (beside_x or beside_y) and Rect2(inner).grow(1.0).has_point(local)


func _collar_height(place: Vector2, local: Vector2, ring: Ring) -> float:
	var edge: Vector2 = place.clamp(bounds.position, bounds.end)
	var away: float = place.distance_to(edge) / STEP
	var axis: int = 0 if is_equal_approx(edge.x, place.x) else 1
	var outside: Vector2i = Vector2i(local.floor())
	var side: int = 1 - axis
	outside[side] = ring.inner.position[side] - 1 if local[side] < ring.inner.position[side] else ring.inner.end[side] + 1
	var after: Vector2i = outside
	after[axis] += 1
	var far: float = lerpf(_raw(outside), _raw(after), local[axis] - outside[axis])
	return lerpf(_world.height_at(edge), far, away)


func create_meshes() -> Array[ArrayMesh]:
	var result: Array[ArrayMesh] = []
	for ring: Ring in _rings:
		var cells: Vector2i = Vector2i(Vector2(ring.outer.size) / ring.stride)
		for row: int in range(0, cells.y, _PIECE):
			for column: int in range(0, cells.x, _PIECE):
				var part: Rect2i = Rect2i(column, row, _PIECE, _PIECE).intersection(Rect2i(Vector2i.ZERO, cells))
				_append(result, _build_piece(ring, part))
	for side: int in 4:
		_append(result, _build_collar(side))
	return result


static func _append(meshes: Array[ArrayMesh], net: SurroundingsNet) -> void:
	if not net.is_empty():
		meshes.append(net.create_mesh())


func _build_piece(ring: Ring, part: Rect2i) -> SurroundingsNet:
	var net: SurroundingsNet = SurroundingsNet.new()
	var hole: Rect2i = ring.inner.grow(1) if ring == _rings[0] else ring.inner
	var numbers: Dictionary[Vector2i, int] = {}
	for row: int in range(part.position.y, part.end.y):
		for column: int in range(part.position.x, part.end.x):
			var near: Vector2i = ring.outer.position + Vector2i(column, row) * ring.stride
			var is_hole: bool = hole.encloses(Rect2i(near, Vector2i.ONE * ring.stride))
			if is_hole and (ring != _rings[0] or not _is_corner(near, ring.inner)):
				continue
			var corners: PackedInt32Array = []
			for offset: Vector2i in [
				Vector2i.ZERO, Vector2i(1, 0), Vector2i.ONE, Vector2i(0, 1)
			] as Array[Vector2i]:
				var node: Vector2i = near + offset * ring.stride
				if not numbers.has(node):
					numbers[node] = net.add(_place(ring, node), _normal(node, ring.stride))
				corners.append(numbers[node])
			net.add_upward(corners[0], corners[1], corners[2])
			net.add_upward(corners[0], corners[2], corners[3])
	return net


## Ob die Masche diagonal an einer Ecke des Spielgebiets liegt.
static func _is_corner(near: Vector2i, inner: Rect2i) -> bool:
	return (
		(near.x == inner.position.x - 1 or near.x == inner.end.x)
		and (near.y == inner.position.y - 1 or near.y == inner.end.y)
	)


func _place(ring: Ring, node: Vector2i) -> Vector3:
	var flat: Vector2 = _origin + Vector2(node) * STEP
	if ring == _rings[0] and ring.inner.grow(1).has_point(node) and _is_on_corner(node, ring.inner):
		return Vector3(flat.x, _world.height_at(flat), flat.y)
	return Vector3(flat.x, node_height(ring, node), flat.y)


static func _is_on_corner(node: Vector2i, inner: Rect2i) -> bool:
	return (
		(node.x == inner.position.x or node.x == inner.end.x)
		and (node.y == inner.position.y or node.y == inner.end.y)
	)


func _normal(node: Vector2i, stride: int) -> Vector3:
	return Vector3(
		_raw(node - Vector2i(stride, 0)) - _raw(node + Vector2i(stride, 0)), STEP * stride * 2.0,
		_raw(node - Vector2i(0, stride)) - _raw(node + Vector2i(0, stride))
	).normalized()


## Kragen an einer Seite: innen die feinen Punkte der Spielwelt, außen das Raster. Ein Saum reicht
## unter das Spielgebiet, damit neben gröberen Geländestufen kein Spalt bleibt.
func _build_collar(side: int) -> SurroundingsNet:
	# Innerhalb der ersten Masche fällt das Gelände der Spielwelt gleichmäßig; darum bleibt eine
	# Schürze, die schmaler ist, überall darunter.
	const APRON: float = 3.0
	const DEPTH: float = 1.5
	const LEAST_DROP: float = 5.0
	var net: SurroundingsNet = SurroundingsNet.new()
	var inner: Rect2i = _rings[0].inner
	var axis: int = side % 2
	var is_far: bool = side >= 2
	var fine: float = _world.grid_step
	var per_cell: int = roundi(STEP / fine)
	var inward: Vector2 = Vector2.ZERO
	inward[1 - axis] = -1.0 if is_far else 1.0
	var line: float = bounds.end[1 - axis] if is_far else bounds.position[1 - axis]
	var edges: PackedInt32Array = []
	var hems: PackedInt32Array = []
	for index: int in inner.size[axis] * per_cell + 1:
		var flat: Vector2 = Vector2(line, line)
		flat[axis] = bounds.position[axis] + index * fine
		var height: float = _world.height_at(flat)
		var normal: Vector3 = _world_normal(flat)
		edges.append(net.add(Vector3(flat.x, height, flat.y), normal))
		var hem: Vector2 = flat + inward * APRON
		var low: float = minf(height - LEAST_DROP, _world.height_at(hem) - DEPTH)
		hems.append(net.add(Vector3(hem.x, low, hem.y), normal))
	var rim: PackedInt32Array = []
	for index: int in inner.size[axis] + 1:
		var node: Vector2i = inner.position
		node[axis] += index
		node[1 - axis] = inner.end[1 - axis] + 1 if is_far else inner.position[1 - axis] - 1
		rim.append(net.add(_place(_rings[0], node), _normal(node, 1)))
	for index: int in inner.size[axis]:
		var middle: int = index * per_cell + floori(per_cell * 0.5)
		for step: int in per_cell:
			var at: int = index * per_cell + step
			net.add_upward(rim[index] if at < middle else rim[index + 1], edges[at], edges[at + 1])
			net.add_upward(edges[at], edges[at + 1], hems[at + 1])
			net.add_upward(edges[at], hems[at + 1], hems[at])
		net.add_upward(rim[index], rim[index + 1], edges[middle])
	return net


func _world_normal(place: Vector2) -> Vector3:
	var step: float = _world.grid_step * 2.0
	return Vector3(
		_world.height_at(place - Vector2(step, 0.0)) - _world.height_at(place + Vector2(step, 0.0)),
		step * 2.0,
		_world.height_at(place - Vector2(0.0, step)) - _world.height_at(place + Vector2(0.0, step))
	).normalized()
