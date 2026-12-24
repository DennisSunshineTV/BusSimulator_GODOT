class_name PolygonIndex
extends RefCounted
## Räumlicher Index für Vielecke mit einer frei wählbaren Kennung.

const _CELL: float = 48.0

var outlines: Array[PackedVector2Array] = []
var bounds: Array[Rect2] = []
var tags: PackedInt32Array = []

var _cells: Dictionary[Vector2i, PackedInt32Array] = {}


func add(outline: PackedVector2Array, tag: int = 0) -> void:
	var box: Rect2 = RoadCorridors.bounds_of(outline)
	var number: int = outlines.size()
	outlines.append(outline)
	bounds.append(box)
	tags.append(tag)
	for cell: Vector2i in _cells_of(box):
		if not _cells.has(cell):
			_cells[cell] = PackedInt32Array()
		_cells[cell].append(number)


static func _cells_of(box: Rect2) -> Array[Vector2i]:
	var low: Vector2i = Vector2i((box.position / _CELL).floor())
	var high: Vector2i = Vector2i((box.end / _CELL).floor())
	var result: Array[Vector2i] = []
	for x: int in range(low.x, high.x + 1):
		for y: int in range(low.y, high.y + 1):
			result.append(Vector2i(x, y))
	return result


## Vielecke, deren Umgebungsrechteck [param area] berührt, in der Reihenfolge der Aufnahme.
func near(area: Rect2) -> PackedInt32Array:
	var found: Dictionary[int, bool] = {}
	for cell: Vector2i in _cells_of(area):
		for number: int in _cells.get(cell, PackedInt32Array()) as PackedInt32Array:
			if bounds[number].intersects(area, true):
				found[number] = true
	var result: PackedInt32Array = PackedInt32Array(found.keys())
	result.sort()
	return result


## Nummer des ersten Vielecks an einer Stelle oder -1.
func find(place: Vector2, except: int = -1) -> int:
	for number: int in _cells.get(Vector2i((place / _CELL).floor()), PackedInt32Array()) as PackedInt32Array:
		if (
			number != except and bounds[number].has_point(place)
			and Geometry2D.is_point_in_polygon(place, outlines[number])
		):
			return number
	return -1


func has(place: Vector2) -> bool:
	return find(place) >= 0
