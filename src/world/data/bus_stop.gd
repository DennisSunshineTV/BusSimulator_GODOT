class_name BusStop
extends Resource
## Haltestellenmast einer Fahrtrichtung.

@export var osm_id: int
@export var name: String
@export var village: String
## Standort des Masts am Fahrbahnrand.
@export var position: Vector3
## Vom Mast zur Fahrbahn.
@export var facing: Vector2
@export var shelter: bool = false
@export var bench: bool = false
## Linien, die hier halten.
@export var lines: PackedStringArray
