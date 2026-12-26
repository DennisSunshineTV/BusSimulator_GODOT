class_name BuildingData
extends Resource
## Gebäude mit Grundriss und abgeleiteten Bauformen.

@export var kind: WorldTypes.BuildingKind
@export var roof: WorldTypes.RoofShape
## Grundriss gegen den Uhrzeigersinn (x = Osten, y = Süden), ohne Schlusspunkt.
@export var footprint: PackedVector2Array
## Höhe des Erdgeschossbodens über Normalnull.
@export var floor_height: float
## Tiefster Geländepunkt am Grundriss.
@export var ground_height: float
@export var levels: int = 2
@export var name: String = ""
@export var street: String = ""
@export var house_number: String = ""
## Branche auf dem Ladenschild; leer ohne Laden oder Betrieb.
@export var trade: String = ""
## Name des Geschäfts, wie er in der Karte steht; leer bei Praxen und Handwerkern, die oft
## Personennamen tragen.
@export var brand: String = ""
## Weiterer Laden unter demselben Dach, etwa der Bäcker im Supermarkt.
@export var annex: String = ""
@export var annex_brand: String = ""
## Ob das Erdgeschoss Schaufenster hat.
@export var has_shop: bool = false
## Unveränderliche Zufallsbasis aus der OSM-Kennung.
@export var variation: int = 0

## Umschließendes Rechteck; wird beim Aufbau des [WorldIndex] berechnet.
var bounds: Rect2


## Aufschrift des Ladenschilds.
func sign_text() -> String:
	return trade if brand.is_empty() else brand


func update_bounds() -> void:
	bounds = Rect2(footprint[0], Vector2.ZERO)
	for point: Vector2 in footprint:
		bounds = bounds.expand(point)
