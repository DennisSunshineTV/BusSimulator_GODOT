class_name RoadBed
extends RefCounted
## Platz für einen Bus rund um eine Strecke: Fahrbahnen und Kreuzungen ohne Gehwege und Inseln
## sowie Hauswände, Mauern und Zäune daneben.

const _CELL: float = 16.0
const _STEP: float = 0.1
## Um so viel überlappen die Stücke, damit an ihren Fugen keine Lücken bleiben.
const _SEAM: float = 0.05
## So nah an einer Kachelgrenze liegende Wände zählen für beide Seiten.
const _WALL_REACH: float = 2.5

var _shapes: Array[PackedVector2Array] = []
var _shapes_at: Dictionary[Vector2i, PackedInt32Array] = {}
var _walls: PackedVector2Array = []
var _walls_at: Dictionary[Vector2i, PackedInt32Array] = {}


## Alles, was in der Nähe von [param points] liegt.
static func around(index: WorldIndex, points: PackedVector3Array) -> RoadBed:
	const REACH: float = 30.0
	var tiles: Dictionary[Vector2i, bool] = {}
	for point: Vector3 in points:
		for corner: Vector2 in [
			Vector2(-REACH, -REACH), Vector2(REACH, -REACH), Vector2(REACH, REACH), Vector2(-REACH, REACH)
		] as Array[Vector2]:
			tiles[WorldStreamer.tile_of(_flat(point) + corner)] = true
	var bed: RoadBed = RoadBed.new()
	for tile: Vector2i in tiles:
		for part: Vector3i in WorldIndex.items(index.roads, tile):
			if index.geometries[part.x].segment.is_drivable():
				bed._add_road(index.geometries[part.x], part.y, part.z)
		for junction: RoadJunction in WorldIndex.items(index.junctions, tile):
			var outline: PackedVector2Array = []
			for point: Vector3 in junction.outline:
				outline.append(_flat(point))
			bed._add_shape(outline)
		for building: BuildingData in WorldIndex.items(index.buildings, tile):
			if building.kind != WorldTypes.BuildingKind.CANOPY:
				for corner: int in building.footprint.size():
					bed._add_wall(building.footprint[corner - 1], building.footprint[corner])
		for item: Array in WorldIndex.items(index.lines, tile):
			var line: LinearFeature = item[0]
			var step: int = item[1]
			if line.kind in [
				WorldTypes.LineKind.FENCE, WorldTypes.LineKind.WALL, WorldTypes.LineKind.HEDGE
			]:
				bed._add_wall(_flat(line.points[step]), _flat(line.points[step + 1]))
	return bed


## Ob an dieser Stelle Fahrbahn liegt.
func has(place: Vector2) -> bool:
	for number: int in _shapes_at.get(_cell_of(place), PackedInt32Array()) as PackedInt32Array:
		if Geometry2D.is_point_in_polygon(place, _shapes[number]):
			return true
	return false


## So weit muss etwas mit der halben Breite [param half] nach [param right] rücken, damit es ganz
## auf der Fahrbahn bleibt; negativ in die Gegenrichtung.
func to_road(place: Vector2, right: Vector2, half: float) -> float:
	const FARTHEST: float = 3.0
	if has(place + right * half) and has(place - right * half) and has(place):
		return 0.0
	var start: float = 0.0
	while not has(place + right * start):
		# Abwechselnd rechts und links nach der Fahrbahn suchen.
		start = -start if start > 0.0 else -start + _STEP
		if start > FARTHEST:
			return 0.0
	var most: float = start + _room(place + right * start, right, half * 2.0)
	var least: float = start - _room(place + right * start, -right, half * 2.0)
	if most - least < half * 2.0:
		return (most + least) * 0.5
	return clampf(0.0, least + half, most - half)


## Fehlender Abstand zu Wänden links (x) und rechts (y).
func missing_room(place: Vector2, right: Vector2, half: float) -> Vector2:
	var missing: Vector2 = Vector2.ZERO
	for number: int in _walls_at.get(_cell_of(place), PackedInt32Array()) as PackedInt32Array:
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
			place, _walls[number], _walls[number + 1]
		)
		var short: float = half - closest.distance_to(place)
		if (closest - place).dot(right) > 0.0:
			missing.y = maxf(missing.y, short)
		else:
			missing.x = maxf(missing.x, short)
	return missing


func _room(place: Vector2, direction: Vector2, farthest: float) -> float:
	var free: float = 0.0
	while free < farthest and has(place + direction * (free + _STEP)):
		free += _STEP
	return free


func _add_road(geometry: RoadGeometry, from: int, to: int) -> void:
	for step: int in range(from + 1, to + 1):
		var a: Vector2 = _flat(geometry.points[step - 1])
		var b: Vector2 = _flat(geometry.points[step])
		var side_a: Vector2 = _flat(geometry.sides[step - 1]) * geometry.halves[step - 1]
		var side_b: Vector2 = _flat(geometry.sides[step]) * geometry.halves[step]
		var seam: Vector2 = (b - a).normalized() * _SEAM
		_add_shape([a - side_a - seam, a + side_a - seam, b + side_b + seam, b - side_b + seam])


func _add_shape(outline: PackedVector2Array) -> void:
	_shapes.append(outline)
	_register(_shapes_at, RoadCorridors.bounds_of(outline), _shapes.size() - 1)


func _add_wall(from: Vector2, to: Vector2) -> void:
	_walls.append(from)
	_walls.append(to)
	_register(
		_walls_at, Rect2(from, Vector2.ZERO).expand(to).grow(_WALL_REACH), _walls.size() - 2
	)


static func _register(cells: Dictionary[Vector2i, PackedInt32Array], box: Rect2, number: int) -> void:
	var first: Vector2i = _cell_of(box.position)
	var last: Vector2i = _cell_of(box.end)
	for x: int in range(first.x, last.x + 1):
		for y: int in range(first.y, last.y + 1):
			var cell: Vector2i = Vector2i(x, y)
			if not cells.has(cell):
				cells[cell] = PackedInt32Array()
			cells[cell].append(number)


static func _cell_of(place: Vector2) -> Vector2i:
	return Vector2i((place / _CELL).floor())


static func _flat(place: Vector3) -> Vector2:
	return Vector2(place.x, place.z)
