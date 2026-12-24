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
## Punkte im Inneren und Dreiecke; deren Nummern zählen zuerst durch [member outline], dann durch
## die Innenpunkte. Ohne Dreiecke ist die Fläche ein Fächer um [member center].
@export var inner: PackedVector3Array
@export var triangles: PackedInt32Array


func point(number: int) -> Vector3:
	return outline[number] if number < outline.size() else inner[number - outline.size()]


## Höhe der Fläche. Außerhalb gilt [param outside].
func height_at(place: Vector2, outside: float) -> float:
	if triangles.is_empty():
		return _fan_height_at(place, outside)
	for at: int in range(0, triangles.size(), 3):
		var a: Vector3 = point(triangles[at])
		var b: Vector3 = point(triangles[at + 1])
		var c: Vector3 = point(triangles[at + 2])
		var to_b: Vector2 = Vector2(b.x - a.x, b.z - a.z)
		var to_c: Vector2 = Vector2(c.x - a.x, c.z - a.z)
		var offset: Vector2 = place - Vector2(a.x, a.z)
		var whole: float = to_b.cross(to_c)
		var share_b: float = offset.cross(to_c) / whole
		var share_c: float = to_b.cross(offset) / whole
		if share_b >= -0.0001 and share_c >= -0.0001 and share_b + share_c <= 1.0001:
			return a.y + (b.y - a.y) * share_b + (c.y - a.y) * share_c
	return outside


func _fan_height_at(place: Vector2, outside: float) -> float:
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
