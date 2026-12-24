class_name RoofWing
extends RefCounted
## Rechteckiger Gebäudeflügel mit eigenem First.

var center: Vector2
## Firstrichtung.
var axis: Vector2
var half_length: float
var half_width: float
## Firsthöhe über der Traufe.
var rise: float
var hipped: bool = false
## Ende in Richtung -axis / +axis liegt in einem anderen Flügel.
var start_inside: bool = false
var end_inside: bool = false


func across() -> Vector2:
	return Vector2(-axis.y, axis.x)


func point(along: float, side: float) -> Vector2:
	return center + axis * along + across() * side


func height_at(place: Vector2) -> float:
	var inward: float = 1.0 - absf((place - center).dot(across())) / half_width
	if has_hips():
		inward = minf(inward, (half_length - absf((place - center).dot(axis))) / half_width)
	return rise * inward


## Zu kurze Flügel bekommen statt des Walms ein Satteldach.
func has_hips() -> bool:
	return hipped and half_length >= half_width * 0.98


func contains(place: Vector2, margin: float) -> bool:
	return (
		absf((place - center).dot(axis)) <= half_length + margin
		and absf((place - center).dot(across())) <= half_width + margin
	)


## Umriss gegen den Uhrzeigersinn, wie bei Grundrissen.
func ring() -> PackedVector2Array:
	return [
		point(-half_length, half_width), point(half_length, half_width),
		point(half_length, -half_width), point(-half_length, -half_width)
	]
