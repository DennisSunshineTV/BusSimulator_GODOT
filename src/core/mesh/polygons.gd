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
