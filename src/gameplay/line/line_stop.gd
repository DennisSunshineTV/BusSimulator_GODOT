class_name LineStop
extends Resource
## Halt einer Linie: wo die vordere Tür stehen soll und wann der Bus planmäßig abfährt.

## Nummer in [member WorldData.bus_stops].
@export var number: int
@export var name: String
@export var village: String
## Strecke entlang der Linie, an der die vordere Tür halten soll.
@export var distance: float
## Bordsteinkante an der vorderen Tür.
@export var kerb: Vector3
## Planmäßige Abfahrt in Minuten nach der ersten Haltestelle.
@export var minute: int


## Name mit Ort, sofern bekannt.
func full_name() -> String:
	return name if village.is_empty() else "%s, %s" % [village, name]
