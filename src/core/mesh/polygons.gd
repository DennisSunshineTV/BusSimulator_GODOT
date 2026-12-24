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
