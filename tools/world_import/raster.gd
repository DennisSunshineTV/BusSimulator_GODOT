class_name Raster
extends RefCounted
## Regelmäßiges Raster mit Füllfunktionen für Flächen und Linien.

var origin: Vector2
var size: Vector2i
var step: float


func _init(area: Rect2, p_step: float) -> void:
	origin = area.position
	step = p_step
	size = Vector2i((area.size / p_step).ceil()) + Vector2i.ONE


func cell_count() -> int:
	return size.x * size.y


func position_of(column: int, row: int) -> Vector2:
	return origin + Vector2(column, row) * step


## Setzt [param value] in allen Rasterpunkten innerhalb der Fläche.
func fill_polygon(
	target: PackedByteArray, outer: PackedVector2Array, holes: Array[PackedVector2Array], value: int
) -> void:
	for cell: int in cells_in(outer, holes):
		target[cell] = value


## Nummern aller Rasterpunkte innerhalb der Fläche.
func cells_in(
	outer: PackedVector2Array, holes: Array[PackedVector2Array] = []
) -> PackedInt32Array:
	var cells: PackedInt32Array = []
	var box: Rect2 = Rect2(outer[0], Vector2.ZERO)
	for point: Vector2 in outer:
		box = box.expand(point)
	var first: int = maxi(0, ceili((box.position.y - origin.y) / step))
	var last: int = mini(size.y - 1, floori((box.end.y - origin.y) / step))
	var rings: Array[PackedVector2Array] = [outer]
	rings.append_array(holes)
	for row: int in range(first, last + 1):
		var y: float = origin.y + row * step
		var crossings: PackedFloat32Array = []
		for ring: PackedVector2Array in rings:
			var previous: Vector2 = ring[-1]
			for point: Vector2 in ring:
				if (previous.y <= y) != (point.y <= y):
					crossings.append(
						previous.x + (y - previous.y) / (point.y - previous.y) * (point.x - previous.x)
					)
				previous = point
		crossings.sort()
		for index: int in range(0, crossings.size() - 1, 2):
			var from: int = maxi(0, ceili((crossings[index] - origin.x) / step))
			var to: int = mini(size.x - 1, floori((crossings[index + 1] - origin.x) / step))
			for column: int in range(from, to + 1):
				cells.append(row * size.x + column)
	return cells


## Rasterpunkte im Rechteck um die Strecke a–b, [param radius] Meter erweitert.
func cells_near(a: Vector2, b: Vector2, radius: float) -> Rect2i:
	var margin: Vector2 = Vector2(radius, radius)
	var low: Vector2i = Vector2i(((a.min(b) - margin - origin) / step).ceil())
	var high: Vector2i = Vector2i(((a.max(b) + margin - origin) / step).floor())
	low = low.max(Vector2i.ZERO)
	return Rect2i(low, (high.min(size - Vector2i.ONE) - low + Vector2i.ONE).max(Vector2i.ZERO))


## Ruft [param visit] mit (Zellindex, Abstand, Anteil entlang a–b) für alle
## Rasterpunkte auf, die höchstens [param radius] von der Strecke entfernt sind.
func visit_near_line(a: Vector2, b: Vector2, radius: float, visit: Callable) -> void:
	var cells: Rect2i = cells_near(a, b, radius)
	var direction: Vector2 = b - a
	var inverse: float = 1.0 / maxf(direction.length_squared(), 0.000001)
	for row: int in range(cells.position.y, cells.end.y):
		for column: int in range(cells.position.x, cells.end.x):
			var offset: Vector2 = position_of(column, row) - a
			var along: float = clampf(offset.dot(direction) * inverse, 0.0, 1.0)
			var distance: float = (offset - direction * along).length()
			if distance <= radius:
				visit.call(row * size.x + column, distance, along)
