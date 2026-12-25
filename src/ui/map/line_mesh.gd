class_name LineMesh
extends RefCounted
## Flaches Mesh aus Linienzügen für die Karte. Die Punkte liegen auf der Mittellinie; erst der
## Shader rückt sie um die Strichbreite zur Seite, damit Linien in jedem Maßstab lesbar bleiben.

## Längste Gehrung an spitzen Knicken als Vielfaches der halben Breite.
const _LONGEST_MITER: float = 1.7

var _places: PackedVector2Array = []
## Richtung zum Rand, an Knicken länger als 1.
var _sides: PackedVector2Array = []
## Halbe Breite in Metern, Seite, Strecke vom Anfang und Art der Linie.
var _details: PackedFloat32Array = []
var _indices: PackedInt32Array = []


## Hängt einen Linienzug an. [param kind] wählt im Shader Farbe und Mindestbreite.
func add(points: PackedVector2Array, half_width: float, kind: int, is_closed: bool = false) -> void:
	var line: PackedVector2Array = _without_doubles(points)
	if is_closed and line.size() > 2:
		line.append(line[0])
	if line.size() < 2:
		return
	var along: float = 0.0
	var count: int = line.size()
	for index: int in count:
		var before: Vector2 = line[index] - line[index - 1] if index > 0 else Vector2.ZERO
		var after: Vector2 = line[index + 1] - line[index] if index < count - 1 else Vector2.ZERO
		if is_closed and index == 0:
			before = line[0] - line[count - 2]
		elif is_closed and index == count - 1:
			after = line[1] - line[0]
		along += before.length() if index > 0 else 0.0
		var side: Vector2 = _miter(before.normalized().orthogonal(), after.normalized().orthogonal())
		for edge: float in [-1.0, 1.0] as Array[float]:
			_places.append(line[index])
			_sides.append(side * edge)
			_details.append_array(PackedFloat32Array([half_width, edge, along, kind]))
		if index > 0:
			var last: int = _places.size() - 1
			_indices.append_array(PackedInt32Array([last - 3, last - 2, last - 1, last - 2, last, last - 1]))


static func _without_doubles(points: PackedVector2Array) -> PackedVector2Array:
	const LEAST: float = 0.01
	var result: PackedVector2Array = []
	for point: Vector2 in points:
		if result.is_empty() or result[-1].distance_to(point) > LEAST:
			result.append(point)
	return result


static func _miter(before: Vector2, after: Vector2) -> Vector2:
	if before == Vector2.ZERO:
		return after
	if after == Vector2.ZERO:
		return before
	var middle: Vector2 = (before + after).normalized()
	var stretch: float = 1.0 / maxf(middle.dot(before), 1.0 / _LONGEST_MITER)
	return middle * stretch if middle != Vector2.ZERO else before


func is_empty() -> bool:
	return _indices.is_empty()


func create() -> ArrayMesh:
	return create_flat(_places, _sides, _details, _indices)


## Flaches Mesh, dessen Punkte erst der Shader in Richtung [param sides] auseinanderrückt.
## [param details]: vier freie Werte je Punkt.
static func create_flat(
	places: PackedVector2Array, sides: PackedVector2Array, details: PackedFloat32Array,
	indices: PackedInt32Array
) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = places
	arrays[Mesh.ARRAY_TEX_UV] = sides
	arrays[Mesh.ARRAY_CUSTOM0] = details
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(
		Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
		Mesh.ARRAY_FLAG_USE_2D_VERTICES | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	)
	return mesh
