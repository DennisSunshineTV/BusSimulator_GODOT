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
## Unveränderliche Zufallsbasis aus der OSM-Kennung.
@export var variation: int = 0
