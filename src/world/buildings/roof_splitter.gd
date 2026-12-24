class_name RoofSplitter
extends RefCounted
## Zerlegt einen Grundriss entlang seiner Ecken in Rechtecke, das größte zuerst. Spätere dürfen
## frühere überdecken: Ein Querflügel reicht so bis unter den Hauptfirst.


## [param local] liegt im Achsensystem des Dachs. Ecken, die höchstens [param tolerance] versetzt
## sind, gelten als eine Flucht.
static func split(local: PackedVector2Array, tolerance: float) -> Array[Rect2]:
	var across: PackedFloat32Array = []
	var down: PackedFloat32Array = []
	for place: Vector2 in local:
		across.append(place.x)
		down.append(place.y)
	var columns: PackedFloat32Array = _merge(across, tolerance)
	var rows: PackedFloat32Array = _merge(down, tolerance)
	var inside: Dictionary[Vector2i, bool] = {}
	for x: int in columns.size() - 1:
		for y: int in rows.size() - 1:
			var middle: Vector2 = Vector2(columns[x] + columns[x + 1], rows[y] + rows[y + 1]) * 0.5
			if Geometry2D.is_point_in_polygon(middle, local):
				inside[Vector2i(x, y)] = true
	var open: Dictionary[Vector2i, bool] = inside.duplicate()
	var result: Array[Rect2] = []
	while not open.is_empty():
		var cells: Rect2i = _largest_block(inside, open, columns, rows)
		for x: int in range(cells.position.x, cells.end.x):
			for y: int in range(cells.position.y, cells.end.y):
				open.erase(Vector2i(x, y))
		result.append(_cells_to_box(cells, columns, rows))
	return result


## Sortiert und fasst dicht beieinanderliegende Werte zu ihrem Mittel zusammen.
static func _merge(values: PackedFloat32Array, tolerance: float) -> PackedFloat32Array:
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	var result: PackedFloat32Array = []
	var from: int = 0
	for index: int in range(1, sorted.size() + 1):
		if index < sorted.size() and sorted[index] - sorted[from] <= tolerance:
			continue
		var sum: float = 0.0
		for member: int in range(from, index):
			sum += sorted[member]
		result.append(sum / (index - from))
		from = index
	return result


## Größtes gefülltes Rechteck, das mindestens eine noch offene Zelle enthält.
static func _largest_block(
	inside: Dictionary[Vector2i, bool], open: Dictionary[Vector2i, bool],
	columns: PackedFloat32Array, rows: PackedFloat32Array
) -> Rect2i:
	var best: Rect2i = Rect2i()
	var best_area: float = 0.0
	for start: Vector2i in inside:
		var height_limit: int = rows.size() - 1
		var x: int = start.x
		while x < columns.size() - 1 and inside.has(Vector2i(x, start.y)):
			var y: int = start.y
			while y < height_limit and inside.has(Vector2i(x, y)):
				y += 1
			height_limit = y
			var block: Rect2i = Rect2i(start, Vector2i(x + 1, height_limit) - start)
			var area: float = _cells_to_box(block, columns, rows).get_area()
			if area > best_area and _touches(block, open):
				best_area = area
				best = block
			x += 1
	return best


static func _touches(block: Rect2i, open: Dictionary[Vector2i, bool]) -> bool:
	for cell: Vector2i in open:
		if block.has_point(cell):
			return true
	return false


static func _cells_to_box(
	cells: Rect2i, columns: PackedFloat32Array, rows: PackedFloat32Array
) -> Rect2:
	var low: Vector2 = Vector2(columns[cells.position.x], rows[cells.position.y])
	return Rect2(low, Vector2(columns[cells.end.x], rows[cells.end.y]) - low)
