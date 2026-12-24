class_name RoadGrid
extends CellGrid
## Suchraster über alle Straßenabschnitte.

## Je Abschnitt Anfang, Ende, Nummer der Straße, Nummer des hinteren Punkts und Straßenklasse.
var from: PackedVector2Array = []
var to: PackedVector2Array = []
var roads: PackedInt32Array = []
var steps: PackedInt32Array = []
var _classes: PackedByteArray = []


static func of(geometries: Array[RoadGeometry]) -> RoadGrid:
	var grid: RoadGrid = RoadGrid.new()
	var boxes: Array[Rect2] = []
	for number: int in geometries.size():
		var points: PackedVector3Array = geometries[number].points
		for step: int in range(1, points.size()):
			var a: Vector2 = Vector2(points[step - 1].x, points[step - 1].z)
			var b: Vector2 = Vector2(points[step].x, points[step].z)
			grid.from.append(a)
			grid.to.append(b)
			grid.roads.append(number)
			grid.steps.append(step)
			grid._classes.append(geometries[number].segment.road_class)
			boxes.append(Rect2(a, Vector2.ZERO).expand(b))
	grid._fill(boxes)
	return grid


## Nummer des nächsten Abschnitts näher als [param reach], sonst -1. Straßen unterhalb von
## [param lowest] zählen nicht. Bei gleichem Abstand gewinnt die kleinere Nummer.
func nearest(place: Vector2, reach: float, lowest: WorldTypes.RoadClass) -> int:
	var best: float = reach
	var found: int = -1
	var cells: Rect2i = _cells_of(Rect2(place, Vector2.ZERO).grow(reach))
	for row: int in range(cells.position.y, cells.end.y):
		var first: int = row * _columns
		for cell: int in range(first + cells.position.x, first + cells.end.x):
			for at: int in range(_starts[cell], _starts[cell + 1]):
				var number: int = _items[at]
				if _classes[number] > lowest:
					continue
				var distance: float = Geometry2D.get_closest_point_to_segment(
					place, from[number], to[number]
				).distance_to(place)
				if distance < best or (distance == best and number < found):
					best = distance
					found = number
	return found
