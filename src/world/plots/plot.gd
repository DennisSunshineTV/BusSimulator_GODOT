class_name Plot
extends RefCounted
## Grundstück eines Wohnhauses mit allem, was darauf angelegt ist. Enthält nur Daten;
## [PlotPlanner] teilt das Land auf, [PlotDesigner] gestaltet es, [PlotLayer] baut es.
##
## Eigene Koordinaten: x entlang der Straße, y vom Gehweg in die Tiefe.

enum Limit { STREET, NEIGHBOUR, OPEN }
enum Paving { PAVERS, SLABS, COBBLE, GRAVEL, CONCRETE, BED }
enum Fence { HEDGE, PICKETS, BARS, MESH, SCREEN, WALL, LOW_WALL }
enum Thing {
	BIN, MAILBOX, TABLE, SWING, TRAMPOLINE, WASHING_LINE, WOOD_STACK, GREENHOUSE, LANTERN,
	RAIN_BARREL, SANDBOX
}


## Kante des Umrisses.
class Edge:
	extends RefCounted
	var from: Vector2
	var to: Vector2
	var limit: Limit
	## Nachbar jenseits der Kante oder [code]null[/code].
	var neighbour: BuildingData


## Befestigte Fläche oder Beet, ein Viereck in Weltkoordinaten.
class Patch:
	extends RefCounted
	## Vorn links, vorn rechts, hinten rechts, hinten links.
	var corners: PackedVector2Array
	var paving: Paving
	## Beginnt am Gehweg und unterbricht dort den Zaun.
	var is_entry: bool = false
	## Waagerecht wie eine Terrasse, statt dem Gelände zu folgen.
	var is_level: bool = false


class Border:
	extends RefCounted
	var from: Vector2
	var to: Vector2
	var kind: Fence
	var height: float
	## Wählt Farbe und Baustoff.
	var look: int
	## Ob das Ende frei steht und einen Pfeiler oder Pfosten bekommt.
	var ends_from: bool = false
	var ends_to: bool = false
	## Ebene, in der ein Drahtzaun steht. Ohne sie folgt er dem Gelände.
	var plane: Plane = Plane()

	## Fußpunkt eines Pfostens.
	func foot(place: Vector2, ground: GroundLevel) -> Vector3:
		if plane.normal.y == 0.0:
			return ground.at(place)
		var rest: float = plane.d - plane.normal.x * place.x - plane.normal.z * place.y
		return Vector3(place.x, rest / plane.normal.y, place.y)

	## So weit liegt der Boden unter dem Fußpunkt.
	func drop(place: Vector2, ground: GroundLevel) -> float:
		return maxf(foot(place, ground).y - ground.height_at(place), 0.0)


class Gate:
	extends RefCounted
	var from: Vector2
	var to: Vector2
	var kind: Fence
	var height: float
	var look: int


class Item:
	extends RefCounted
	var thing: Thing
	var place: Vector2
	var turn: float
	var look: int


class Plant:
	extends RefCounted
	var species: TreeSpecies.Id
	var place: Vector2
	var size: float


class Car:
	extends RefCounted
	var place: Vector2
	## Blickrichtung.
	var heading: Vector2
	var look: int


var house: BuildingData
## Haus und zugeordnete Nebengebäude.
var buildings: Array[BuildingData] = []
## Punkt am Gehwegrand vor dem Haus, Ursprung der eigenen Koordinaten.
var origin: Vector2
var along: Vector2
var inward: Vector2
var sides: Array[Edge] = []
var outline: PackedVector2Array = []
var bounds: Rect2
var patches: Array[Patch] = []
var borders: Array[Border] = []
var gates: Array[Gate] = []
var items: Array[Item] = []
var plants: Array[Plant] = []
var cars: Array[Car] = []


func to_world(local: Vector2) -> Vector2:
	return origin + along * local.x + inward * local.y


func to_local(place: Vector2) -> Vector2:
	return Vector2((place - origin).dot(along), (place - origin).dot(inward))


func contains(place: Vector2) -> bool:
	return bounds.has_point(place) and Geometry2D.is_point_in_polygon(place, outline)
