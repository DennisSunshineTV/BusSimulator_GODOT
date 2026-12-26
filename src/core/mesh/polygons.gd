class_name Polygons
extends RefCounted
## Vieleckrechnung relativ zur ersten Ecke. Die Welt misst Kilometer; mit einfacher Genauigkeit
## gelten kleine Stücke weit weg vom Ursprung sonst als leer, unzerlegbar oder falsch herum.

## Näher beieinanderliegende Punkte gelten beim Zerlegen als einer.
const _SAME: float = 0.002


static func _local(outline: PackedVector2Array) -> PackedVector2Array:
	return Transform2D(0.0, -outline[0]) * outline


## Wie [method Geometry2D.triangulate_polygon]; leer nur bei entarteten Umrissen.
static func triangulate(outline: PackedVector2Array) -> PackedInt32Array:
	if outline.size() < 3:
		return []
	var shape: PackedVector2Array = _local(outline)
	var triangles: PackedInt32Array = Geometry2D.triangulate_polygon(shape)
	if not triangles.is_empty():
		return triangles
	var kept: PackedInt32Array = []
	var corners: PackedVector2Array = []
	for index: int in shape.size():
		var is_new: bool = (
			corners.is_empty()
			or corners[-1].distance_to(shape[index]) > _SAME and corners[0].distance_to(shape[index]) > _SAME
		)
		if is_new:
			kept.append(index)
			corners.append(shape[index])
	if corners.size() == shape.size() or corners.size() < 3:
		return []
	for index: int in Geometry2D.triangulate_polygon(corners):
		triangles.append(kept[index])
	return triangles


## Rückt den Umriss nach außen, bei negativem Wert nach innen.
static func offset(outline: PackedVector2Array, distance: float) -> Array[PackedVector2Array]:
	return _placed(
		Geometry2D.offset_polygon(_solid(outline, outline[0]), distance, Geometry2D.JOIN_MITER), outline[0]
	)


## Gemeinsame Fläche zweier Umrisse.
static func intersect(a: PackedVector2Array, b: PackedVector2Array) -> Array[PackedVector2Array]:
	return _placed(Geometry2D.intersect_polygons(_solid(a, a[0]), _solid(b, a[0])), a[0])


## Was von [param a] ohne [param b] übrig bleibt. Löcher entfallen.
static func clip(a: PackedVector2Array, b: PackedVector2Array) -> Array[PackedVector2Array]:
	return _placed(Geometry2D.clip_polygons(_solid(a, a[0]), _solid(b, a[0])), a[0])


## Relativ zu [param origin] und so herum, dass Godot die Fläche nicht für ein Loch hält.
static func _solid(outline: PackedVector2Array, origin: Vector2) -> PackedVector2Array:
	var shape: PackedVector2Array = Transform2D(0.0, -origin) * outline
	if Geometry2D.is_polygon_clockwise(shape):
		shape.reverse()
	return shape


static func _placed(shapes: Array[PackedVector2Array], at: Vector2) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for shape: PackedVector2Array in shapes:
		if not Geometry2D.is_polygon_clockwise(shape):
			result.append(Transform2D(0.0, at) * shape)
	return result


static func _signed_area(outline: PackedVector2Array) -> float:
	var shape: PackedVector2Array = _local(outline)
	var sum: float = 0.0
	for index: int in shape.size():
		sum += shape[index - 1].cross(shape[index])
	return sum * 0.5


static func area(outline: PackedVector2Array) -> float:
	return absf(_signed_area(outline))


## Umlaufsinn wie [method Geometry2D.is_polygon_clockwise].
static func is_clockwise(outline: PackedVector2Array) -> bool:
	return _signed_area(outline) < 0.0


## Ausgleichende Ebene durch die Ecken eines Umrisses, mit der Oberseite nach oben.
static func plane_of(corners: PackedVector3Array) -> Plane:
	var middle: Vector3 = Vector3.ZERO
	var normal: Vector3 = Vector3.ZERO
	for index: int in corners.size():
		middle += corners[index] / corners.size()
		normal += (corners[index - 1] - corners[0]).cross(corners[index] - corners[0])
	normal = normal.normalized()
	return Plane(normal if normal.y > 0.0 else -normal, middle)


## Ob eine Stelle im Umriss liegt. [method Geometry2D.is_point_in_polygon] irrt sich weit weg vom
## Ursprung und an großen Flächen bei etwa jeder hundertsten Stelle.
static func contains(outline: PackedVector2Array, place: Vector2) -> bool:
	var result: bool = false
	if outline.is_empty():
		return result
	var a: Vector2 = outline[-1]
	for b: Vector2 in outline:
		if (a.y > place.y) != (b.y > place.y):
			if place.x < (b.x - a.x) * (place.y - a.y) / (b.y - a.y) + a.x:
				result = not result
		a = b
	return result


## Abstand zweier achsparalleler Rechtecke; 0, wenn sie sich berühren.
static func box_gap(a: Rect2, b: Rect2) -> float:
	var x: float = maxf(maxf(a.position.x - b.end.x, b.position.x - a.end.x), 0.0)
	var y: float = maxf(maxf(a.position.y - b.end.y, b.position.y - a.end.y), 0.0)
	return sqrt(x * x + y * y)


## Das nächstgelegene Punktepaar zweier Vielecke.
static func closest_points(a: PackedVector2Array, b: PackedVector2Array) -> PackedVector2Array:
	var result: PackedVector2Array = [a[0], b[0]]
	var best: float = INF
	for i: int in a.size():
		for j: int in b.size():
			var pair: PackedVector2Array = Geometry2D.get_closest_points_between_segments(
				a[i - 1], a[i], b[j - 1], b[j]
			)
			var distance: float = pair[0].distance_squared_to(pair[1])
			if distance < best:
				best = distance
				result = pair
	return result
