class_name SurroundingsNet
extends RefCounted
## Dreiecksnetz mit gemeinsamen Eckpunkten, nur mit den Angaben, die das Umland braucht.

var points: PackedVector3Array = []
var normals: PackedVector3Array = []
## Leer oder je Punkt eine Farbe.
var colors: PackedColorArray = []
var indices: PackedInt32Array = []


func is_empty() -> bool:
	return indices.is_empty()


func add(point: Vector3, normal: Vector3) -> int:
	points.append(point)
	normals.append(normal)
	return points.size() - 1


func add_colored(point: Vector3, normal: Vector3, color: Color) -> int:
	colors.append(color)
	return add(point, normal)


## Dreieck, dessen Vorderseite nach oben zeigt, egal in welcher Reihenfolge die Ecken kommen.
func add_upward(a: int, b: int, c: int) -> void:
	var flat: float = (
		(points[b].x - points[a].x) * (points[c].z - points[a].z)
		- (points[b].z - points[a].z) * (points[c].x - points[a].x)
	)
	add_triangle(a, b if flat > 0.0 else c, c if flat > 0.0 else b)


func add_triangle(a: int, b: int, c: int) -> void:
	indices.append(a)
	indices.append(b)
	indices.append(c)


func create_mesh() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	if not colors.is_empty():
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
