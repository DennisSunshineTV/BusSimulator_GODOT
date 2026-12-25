class_name YardData
extends Resource
## Befestigte Fläche abseits der Straßen: Parkplatz, Betriebshof oder Vorplatz.

## Was jenseits einer Kante liegt. Werte werden gespeichert: nur hinten ergänzen.
enum Edge { FREE, SEAM, ROAD, WALL }
enum Goods { BLOCKS, PAVERS, CONTAINER, SKIP, BALES, PALLETS }

@export var kind: WorldTypes.YardKind
@export var surface: WorldTypes.Surface
## Umriss gegen den Uhrzeigersinn (x = Osten, y = Süden), ohne Löcher und Schlusspunkt.
@export var outline: PackedVector2Array
## [enum Edge] je Kante, von Punkt i nach i + 1.
@export var edges: PackedByteArray
@export var rows: Array[BayRow] = []
## Zaunlinien außerhalb der Fläche.
@export var fences: Array[PackedVector2Array] = []
## Eingefasste Baumscheiben, je vier Ecken.
@export var beds: Array[PackedVector2Array] = []
## Ort (x, y) und Drehung (z) der gelagerten Dinge.
@export var goods: PackedVector3Array
## [enum Goods] je Eintrag in [member goods].
@export var goods_kinds: PackedByteArray
## Unveränderliche Zufallsbasis.
@export var variation: int = 0

var bounds: Rect2
## Alter und Zufallsbasis der Decke, gemeinsam für einen ganzen Platz ([PavedLots]).
var character: StreetCharacter


func update_bounds() -> void:
	bounds = Rect2(outline[0], Vector2.ZERO)
	for point: Vector2 in outline:
		bounds = bounds.expand(point)


func contains(place: Vector2) -> bool:
	return bounds.has_point(place) and Geometry2D.is_point_in_polygon(place, outline)


## Von der Fläche weg zeigende Senkrechte einer Kante.
func outward(edge: int) -> Vector2:
	var step: Vector2 = outline[(edge + 1) % outline.size()] - outline[edge]
	return -step.orthogonal().normalized()
