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


## Höhe der Fläche; sie ist ein Fächer um [member center]. Außerhalb gilt [param outside].
func height_at(place: Vector2, outside: float) -> float:
	var middle: Vector2 = Vector2(center.x, center.z)
	for index: int in outline.size():
		var a: Vector3 = outline[index - 1]
		var b: Vector3 = outline[index]
		var to_a: Vector2 = Vector2(a.x, a.z) - middle
		var to_b: Vector2 = Vector2(b.x, b.z) - middle
		var whole: float = to_a.cross(to_b)
		if absf(whole) < 0.0001:
			continue
		var share_a: float = (place - middle).cross(to_b) / whole
		var share_b: float = to_a.cross(place - middle) / whole
		if share_a >= -0.0001 and share_b >= -0.0001 and share_a + share_b <= 1.0001:
			return center.y + (a.y - center.y) * share_a + (b.y - center.y) * share_b
	return outside
