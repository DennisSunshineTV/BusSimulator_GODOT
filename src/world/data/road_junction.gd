class_name RoadJunction
extends Resource
## Kreuzungs- oder Wendefläche, an der Straßenabschnitte zusammentreffen.

@export var center: Vector3
@export var surface: WorldTypes.Surface
## Geschlossener Rand gegen den Uhrzeigersinn von oben gesehen.
@export var outline: PackedVector3Array
## Bordsteinkurven zwischen benachbarten Straßen, aufeinanderfolgend abgelegt.
@export var corners: Array[PackedVector3Array] = []
## Gehwegbreite je Bordsteinkurve am Anfang (x) und Ende (y).
@export var corner_sidewalks: PackedVector2Array
@export var in_town: bool = false
