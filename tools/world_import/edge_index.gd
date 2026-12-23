class_name EdgeIndex
extends RefCounted
## Räumlicher Index für Strecken, um nahe Kanten schnell zu finden.

const _CELL: float = 40.0

var starts: PackedVector2Array = []
var ends: PackedVector2Array = []
## Frei wählbare Kennung je Strecke.
var owners: PackedInt32Array = []

var _cells: Dictionary[Vector2i, PackedInt32Array] = {}


func add(a: Vector2, b: Vector2, owner: int) -> void:
	var index: int = starts.size()
	starts.append(a)
	ends.append(b)
	owners.append(owner)
	var low: Vector2i = Vector2i((a.min(b) / _CELL).floor())
	var high: Vector2i = Vector2i((a.max(b) / _CELL).floor())
	for x: int in range(low.x, high.x + 1):
		for y: int in range(low.y, high.y + 1):
			var cell: Vector2i = Vector2i(x, y)
			if not _cells.has(cell):
				_cells[cell] = PackedInt32Array()
			_cells[cell].append(index)


## Kanten, deren Zelle im Umkreis liegt (kann weiter entfernte enthalten).
func near(center: Vector2, radius: float) -> PackedInt32Array:
	var found: Dictionary[int, bool] = {}
	var extent: Vector2 = Vector2(radius, radius)
	var low: Vector2i = Vector2i(((center - extent) / _CELL).floor())
	var high: Vector2i = Vector2i(((center + extent) / _CELL).floor())
	for x: int in range(low.x, high.x + 1):
		for y: int in range(low.y, high.y + 1):
			for index: int in _cells.get(Vector2i(x, y), PackedInt32Array()) as PackedInt32Array:
				found[index] = true
	return PackedInt32Array(found.keys())
