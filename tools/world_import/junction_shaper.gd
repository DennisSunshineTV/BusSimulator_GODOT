class_name JunctionShaper
extends RefCounted
## Gibt Kreuzungsflächen ihre Form: Höhen am Rand, Punkte im Inneren und die Dreiecke dazwischen.

## Abstand der Punkte entlang der Hauptstraße und daneben.
const _SPACING: float = 1.8
const _LEAST_GAP: float = 0.7

var _junction: RoadJunction
var _relief: JunctionRelief
var _outline: PackedVector2Array = []


static func shape(junctions: Array[RoadJunction], segments: Array[RoadSegment]) -> void:
	var roads: Array[RoadGeometry] = []
	for segment: RoadSegment in segments:
		if segment.is_drivable():
			roads.append(RoadGeometry.create(segment))
	var arms: Dictionary[RoadJunction, JunctionArms] = JunctionArms.collect(junctions, roads)
	var work: Callable = func(number: int) -> void:
		var junction: RoadJunction = junctions[number]
		# Wendeplätze mit nur einer Zufahrt sind schon eben.
		if arms[junction].arms.size() > 1:
			JunctionShaper.new()._shape(junction, arms[junction])
	WorkerThreadPool.wait_for_group_task_completion(
		WorkerThreadPool.add_group_task(work, junctions.size(), -1, true)
	)


func _shape(junction: RoadJunction, arms: JunctionArms) -> void:
	_junction = junction
	_relief = JunctionRelief.create(arms)
	_level_rim()
	junction.center.y = _relief.height_at(_flat(junction.center))
	for point: Vector3 in junction.outline:
		_outline.append(_flat(point))
	_triangulate()


## Höhen entlang der Bordsteinkurven; an den Einmündungen bleibt genau deren Höhe.
func _level_rim() -> void:
	var levels: Dictionary[Vector2, float] = {}
	for number: int in _junction.corners.size():
		var corner: PackedVector3Array = _junction.corners[number]
		var along: PackedFloat32Array = RoadEdge.distances_along(corner)
		var first_gap: float = corner[0].y - _relief.height_at(_flat(corner[0]))
		var last_gap: float = corner[-1].y - _relief.height_at(_flat(corner[-1]))
		for index: int in range(1, corner.size() - 1):
			corner[index].y = _relief.height_at(_flat(corner[index])) + lerpf(
				first_gap, last_gap, along[index] / maxf(along[-1], 0.001)
			)
			levels[_flat(corner[index])] = corner[index].y
		_junction.corners[number] = corner
	for index: int in _junction.outline.size():
		var place: Vector2 = _flat(_junction.outline[index])
		_junction.outline[index].y = levels.get(place, _junction.outline[index].y)


## Punkte auf Achse und Rändern der Hauptstraße und in den Flächen daneben.
func _inner_points() -> PackedVector2Array:
	var result: PackedVector2Array = []
	var axis: PackedVector2Array = _relief.center_line()
	var step: int = maxi(roundi(_SPACING / axis[0].distance_to(axis[1])), 1)
	for row: int in range(step, axis.size() - 1, step):
		var ahead: Vector2 = (axis[row + 1] - axis[row - 1]).normalized()
		var side: Vector2 = Vector2(-ahead.y, ahead.x) * _relief.half_width(row / (axis.size() - 1.0))
		for lateral: float in [-1.0, 0.0, 1.0] as Array[float]:
			_try_point(result, axis[row] + side * lateral)
	var area: Rect2 = RoadCorridors.bounds_of(_outline)
	for x: int in ceili(area.size.x / _SPACING):
		for y: int in ceili(area.size.y / _SPACING):
			var place: Vector2 = area.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * _SPACING
			if _relief.distance_beside(place) > _LEAST_GAP:
				_try_point(result, place)
	return result


func _try_point(points: PackedVector2Array, place: Vector2) -> void:
	if not Geometry2D.is_point_in_polygon(place, _outline):
		return
	for index: int in _outline.size():
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
			place, _outline[index - 1], _outline[index]
		)
		if closest.distance_to(place) < _LEAST_GAP:
			return
	for other: Vector2 in points:
		if other.distance_to(place) < _LEAST_GAP:
			return
	points.append(place)


## Dreiecke über Rand und Innenpunkten, Vorderseiten nach oben. Umrisse, die sich selbst
## schneiden, bleiben ohne.
func _triangulate() -> void:
	const SLIVER: float = 0.0002
	const TOLERANCE: float = 0.02
	# Nahe am Ursprung rechnet es sich genauer.
	var origin: Vector2 = _flat(_junction.center)
	var rim: PackedVector2Array = []
	for place: Vector2 in _outline:
		rim.append(place - origin)
	var mesh: TriangleNet = TriangleNet.create(rim)
	for place: Vector2 in _inner_points():
		mesh.add(place - origin)
	if absf(mesh.area() - Polygons.area(rim)) > TOLERANCE:
		return
	for number: int in range(rim.size(), mesh.points.size()):
		var place: Vector2 = mesh.points[number] + origin
		_junction.inner.append(Vector3(place.x, _relief.height_at(place), place.y))
	for at: int in range(0, mesh.triangles.size(), 3):
		var a: Vector2 = mesh.points[mesh.triangles[at]]
		var b: Vector2 = mesh.points[mesh.triangles[at + 1]]
		var c: Vector2 = mesh.points[mesh.triangles[at + 2]]
		if (b - a).cross(c - a) * 0.5 > SLIVER:
			_junction.triangles.append_array(mesh.triangles.slice(at, at + 3))


static func _flat(place: Vector3) -> Vector2:
	return Vector2(place.x, place.z)
