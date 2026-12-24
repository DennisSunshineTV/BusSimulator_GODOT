class_name CellGrid
extends RefCounted
## Suchraster über Rechtecke: nennt alle Einträge, die einen Ausschnitt berühren.
##
## Die Einträge aller Felder liegen hintereinander in einem Zahlenfeld. Abfragen lesen nur
## eigene Zahlenfelder und bremsen sich deshalb über mehrere Threads kaum aus.

const CELL: float = 24.0

var _corner: Vector2
var _columns: int = 0
var _rows: int = 0
## Beginn jedes Feldes in [member _items]; ein Wert mehr, als es Felder gibt.
var _starts: PackedInt32Array = [0]
var _items: PackedInt32Array = []
var _boxes: Array[Rect2] = []


static func create(boxes: Array[Rect2]) -> CellGrid:
	var grid: CellGrid = CellGrid.new()
	grid._fill(boxes)
	return grid


func _fill(boxes: Array[Rect2]) -> void:
	_boxes = boxes
	if boxes.is_empty():
		return
	var area: Rect2 = boxes[0]
	for box: Rect2 in boxes:
		area = area.merge(box)
	_corner = area.position
	_columns = floori(area.size.x / CELL) + 1
	_rows = floori(area.size.y / CELL) + 1
	# Erst zählen, dann einsortieren: So liegt alles lückenlos hintereinander.
	_starts.resize(_columns * _rows + 1)
	for box: Rect2 in boxes:
		for cell: int in _cell_numbers(_cells_of(box)):
			_starts[cell + 1] += 1
	for cell: int in _columns * _rows:
		_starts[cell + 1] += _starts[cell]
	_items.resize(_starts[_columns * _rows])
	var next: PackedInt32Array = _starts.duplicate()
	for number: int in boxes.size():
		for cell: int in _cell_numbers(_cells_of(boxes[number])):
			_items[next[cell]] = number
			next[cell] += 1


func _cell_numbers(cells: Rect2i) -> PackedInt32Array:
	var result: PackedInt32Array = []
	for row: int in range(cells.position.y, cells.end.y):
		for column: int in range(cells.position.x, cells.end.x):
			result.append(row * _columns + column)
	return result


## Felder, die ein Rechteck berührt; leer, wenn es neben dem Raster liegt.
func _cells_of(box: Rect2) -> Rect2i:
	var low: Vector2i = Vector2i(((box.position - _corner) / CELL).floor()).max(Vector2i.ZERO)
	var high: Vector2i = Vector2i(((box.end - _corner) / CELL).floor()).min(
		Vector2i(_columns - 1, _rows - 1)
	)
	return Rect2i(low, (high - low + Vector2i.ONE).max(Vector2i.ZERO))


## Nummern aller Einträge, die [param box] überlappen, jede einmal.
func query(box: Rect2) -> PackedInt32Array:
	var result: PackedInt32Array = []
	var cells: Rect2i = _cells_of(box)
	for row: int in range(cells.position.y, cells.end.y):
		for column: int in range(cells.position.x, cells.end.x):
			var cell: int = row * _columns + column
			for at: int in range(_starts[cell], _starts[cell + 1]):
				var number: int = _items[at]
				if not _boxes[number].intersects(box):
					continue
				# Große Einträge stehen in mehreren Feldern; es zählt das erste des Ausschnitts.
				var first: Vector2i = Vector2i(((_boxes[number].position - _corner) / CELL).floor())
				if maxi(first.x, cells.position.x) == column and maxi(first.y, cells.position.y) == row:
					result.append(number)
	return result
