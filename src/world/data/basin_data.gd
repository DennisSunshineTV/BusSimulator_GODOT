class_name BasinData
extends Resource
## Stehendes Gewässer: Teich, gemauertes Becken oder eine Mulde, die nur bei Regen vollläuft.

## Werte werden gespeichert: nur hinten ergänzen.
enum Kind { POND, TANK, HOLLOW }

@export var kind: Kind
## Uferlinie, Innenkante der Wand oder Rand der Mulde, umlaufend wie [member YardData.outline].
@export var outline: PackedVector2Array
## Wasserspiegel, bei einer Mulde die mittlere Höhe der Sohle.
@export var level: float

var bounds: Rect2


func update_bounds() -> void:
	bounds = Rect2(outline[0], Vector2.ZERO)
	for point: Vector2 in outline:
		bounds = bounds.expand(point)


func contains(place: Vector2) -> bool:
	return bounds.has_point(place) and Geometry2D.is_point_in_polygon(place, outline)


## Abstand zum Rand, innen negativ.
func distance_to(place: Vector2) -> float:
	var best: float = INF
	for index: int in outline.size():
		best = minf(best, Geometry2D.get_closest_point_to_segment(
			place, outline[index - 1], outline[index]
		).distance_squared_to(place))
	return sqrt(best) * (-1.0 if contains(place) else 1.0)


## Vom Wasser weg zeigende Richtung an jedem Punkt des Umrisses. An Knicken etwas länger als 1,
## damit Streifen entlang des Rands gleich breit bleiben.
func outward() -> PackedVector2Array:
	const LONGEST: float = 1.4
	var result: PackedVector2Array = []
	for index: int in outline.size():
		var before: Vector2 = -(outline[index] - outline[index - 1]).orthogonal().normalized()
		var after: Vector2 = -(outline[(index + 1) % outline.size()] - outline[index]).orthogonal().normalized()
		var middle: Vector2 = (before + after).normalized()
		result.append(middle * minf(1.0 / maxf(middle.dot(after), 0.1), LONGEST))
	return result
