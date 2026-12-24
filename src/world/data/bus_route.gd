class_name BusRoute
extends Resource
## Linienweg einer Fahrtrichtung innerhalb der Spielwelt.

@export var line: String
@export var name: String
@export var origin: String
@export var destination: String
@export var via: String
## Takt in Minuten, 0 wenn unbekannt.
@export var interval: int
## Betriebszeit an Werktagen in Stunden.
@export var first_hour: int = 5
@export var last_hour: int = 23
## Haltestellen in Fahrtreihenfolge (Index in [member WorldData.bus_stops]).
@export var stops: PackedInt32Array
## Straßenabschnitte in Fahrtreihenfolge (Index in [member WorldData.roads]).
@export var segments: PackedInt32Array
## Je Abschnitt 1, wenn er in Richtung seiner Punkte befahren wird.
@export var forwards: PackedByteArray
