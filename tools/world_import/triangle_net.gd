class_name TriangleNet
extends RefCounted
## Dreiecksnetz einer Fläche mit festem Rand. Punkte im Inneren kommen einzeln hinzu; die Dreiecke
## bleiben dabei so gleichmäßig wie möglich (Delaunay-Bedingung, außer am Rand).

## Zuerst die Punkte des Rands, dann die eingefügten.
var points: PackedVector2Array = []
## Je drei Punkte mit positivem Kreuzprodukt.
var triangles: PackedInt32Array = []

## Dreieck links jeder gerichteten Kante. Randkanten haben nur auf einer Seite eines.
var _triangle_at: Dictionary[Vector2i, int] = {}


## Netz ohne Innenpunkte; leer, wenn sich der Umriss selbst schneidet.
static func create(outline: PackedVector2Array) -> TriangleNet:
	var mesh: TriangleNet = TriangleNet.new()
	mesh.points = outline.duplicate()
	var found: PackedInt32Array = Geometry2D.triangulate_polygon(outline)
	var edges: Array[Vector2i] = []
	for at: int in range(0, found.size(), 3):
		var a: int = found[at]
		var b: int = found[at + 1]
		var c: int = found[at + 2]
		if (outline[b] - outline[a]).cross(outline[c] - outline[a]) < 0.0:
			var swap: int = b
			b = c
			c = swap
		mesh.triangles.append_array([a, b, c])
		mesh._register(at)
		edges.append_array([Vector2i(a, b), Vector2i(b, c), Vector2i(c, a)])
	mesh._settle(edges)
	return mesh


## Fügt einen Punkt ein, falls er in der Fläche liegt.
func add(place: Vector2) -> void:
	var at: int = _find(place)
	if at < 0:
		return
	var number: int = points.size()
	points.append(place)
	var a: int = triangles[at]
	var b: int = triangles[at + 1]
	var c: int = triangles[at + 2]
	triangles[at + 2] = number
	_register(at)
	triangles.append_array([b, c, number, c, a, number])
	_register(triangles.size() - 6)
	_register(triangles.size() - 3)
	_settle([Vector2i(a, b), Vector2i(b, c), Vector2i(c, a)])


func area() -> float:
	var result: float = 0.0
	for at: int in range(0, triangles.size(), 3):
		var a: Vector2 = points[triangles[at]]
		result += (points[triangles[at + 1]] - a).cross(points[triangles[at + 2]] - a) * 0.5
	return result


func _register(at: int) -> void:
	for corner: int in 3:
		_triangle_at[Vector2i(triangles[at + corner], triangles[at + (corner + 1) % 3])] = at


func _find(place: Vector2) -> int:
	for at: int in range(0, triangles.size(), 3):
		var a: Vector2 = points[triangles[at]]
		var b: Vector2 = points[triangles[at + 1]]
		var c: Vector2 = points[triangles[at + 2]]
		if (
			(b - a).cross(place - a) >= 0.0 and (c - b).cross(place - b) >= 0.0
			and (a - c).cross(place - c) >= 0.0
		):
			return at
	return -1


## Tauscht Diagonalen, bis kein Dreieck mehr einen Punkt seines Nachbarn umschließt.
func _settle(open: Array[Vector2i]) -> void:
	const MOST: int = 20000
	for _step: int in MOST:
		if open.is_empty():
			return
		var edge: Vector2i = open.pop_back()
		var back: Vector2i = Vector2i(edge.y, edge.x)
		if not _triangle_at.has(edge) or not _triangle_at.has(back):
			continue
		var near: int = _triangle_at[edge]
		var far: int = _triangle_at[back]
		var p: int = _opposite(near, edge)
		var q: int = _opposite(far, edge)
		if not _is_unbalanced(points[edge.x], points[edge.y], points[p], points[q]):
			continue
		_triangle_at.erase(edge)
		_triangle_at.erase(back)
		_replace(near, edge.x, q, p)
		_replace(far, q, edge.y, p)
		open.append_array(
			[Vector2i(edge.x, q), Vector2i(q, edge.y), Vector2i(edge.y, p), Vector2i(p, edge.x)]
		)


func _replace(at: int, a: int, b: int, c: int) -> void:
	triangles[at] = a
	triangles[at + 1] = b
	triangles[at + 2] = c
	_register(at)


func _opposite(at: int, edge: Vector2i) -> int:
	for corner: int in 3:
		var number: int = triangles[at + corner]
		if number != edge.x and number != edge.y:
			return number
	return -1


## Ob die Winkel gegenüber der Kante a–b zusammen mehr als 180° ergeben.
static func _is_unbalanced(a: Vector2, b: Vector2, p: Vector2, q: Vector2) -> bool:
	const TOLERANCE: float = 0.00001
	var from_p: Vector2 = (a - p).normalized()
	var to_p: Vector2 = (b - p).normalized()
	var from_q: Vector2 = (b - q).normalized()
	var to_q: Vector2 = (a - q).normalized()
	return from_p.cross(to_p) * from_q.dot(to_q) + from_p.dot(to_p) * from_q.cross(to_q) < -TOLERANCE
