class_name LookdevView
extends RefCounted
## Feste Kameraposition mit Sonnenstand.

var id: String
var position: Vector3
var target: Vector3
var sun_azimuth: float


func _init(p_id: String, p_position: Vector3, p_target: Vector3, p_sun_azimuth: float) -> void:
	id = p_id
	position = p_position
	target = p_target
	sun_azimuth = p_sun_azimuth
