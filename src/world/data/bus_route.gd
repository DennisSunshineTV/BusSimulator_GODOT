class_name BusRoute
extends Resource
## Linienweg einer Fahrtrichtung innerhalb der Spielwelt.

@export var line: String
@export var name: String
@export var destination: String
## Haltestellen in Fahrtreihenfolge (Index in [member WorldData.bus_stops]).
@export var stops: PackedInt32Array
## Straßenabschnitte in Fahrtreihenfolge (Index in [member WorldData.roads]).
@export var segments: PackedInt32Array
## Je Abschnitt 1, wenn er in Richtung seiner Punkte befahren wird.
@export var forwards: PackedByteArray
