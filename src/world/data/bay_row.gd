class_name BayRow
extends Resource
## Zusammenhängende Reihe gleicher Stellplätze.

## Ecke der ersten Stelle an der Fahrgasse.
@export var origin: Vector2
@export var along: Vector2
## Von der Fahrgasse in die Stellplätze hinein.
@export var inward: Vector2
@export var count: int
## Breite entlang der Reihe und Tiefe.
@export var bay: Vector2
## Autos stehen längs der Reihe statt quer.
@export var is_parallel: bool = false


func center_of(number: int) -> Vector2:
	return origin + along * bay.x * (number + 0.5) + inward * bay.y * 0.5


func outline() -> PackedVector2Array:
	var length: Vector2 = along * bay.x * count
	return [origin, origin + length, origin + length + inward * bay.y, origin + inward * bay.y]
