class_name CarSpot
extends RefCounted
## Ein geparktes Auto: Modell, Farbe und Standort.

## Abstand der Aufstandspunkte von der Wagenmitte.
const _HALF_BASE: float = 1.3
const _HALF_TRACK: float = 0.75

var model: CarShape.Id
var paint: Color
var place: Transform3D


## Stellt ein Auto mit allen Rädern auf den Boden. [param level] liefert die Höhe einer Stelle.
static func on_ground(at: Vector2, heading: Vector2, look: int, level: Callable) -> CarSpot:
	var side: Vector2 = Vector2(-heading.y, heading.x)
	var wheels: PackedVector3Array = []
	for offset: Vector2 in [
		heading * _HALF_BASE - side * _HALF_TRACK, heading * _HALF_BASE + side * _HALF_TRACK,
		-heading * _HALF_BASE + side * _HALF_TRACK, -heading * _HALF_BASE - side * _HALF_TRACK
	] as Array[Vector2]:
		var height: float = level.call(at + offset)
		wheels.append(Vector3(at.x + offset.x, height, at.y + offset.y))
	return _create(wheels, look)


## Auto auf der Fahrbahn; [param side] ist der Abstand der Wagenmitte nach rechts.
static func on_road(
	geometry: RoadGeometry, distance: float, side: float, is_forward: bool, look: int
) -> CarSpot:
	var ahead: float = _HALF_BASE if is_forward else -_HALF_BASE
	var right: float = _HALF_TRACK if is_forward else -_HALF_TRACK
	return _create([
		geometry.sample(distance + ahead, side - right), geometry.sample(distance + ahead, side + right),
		geometry.sample(distance - ahead, side + right), geometry.sample(distance - ahead, side - right)
	], look)


## [param wheels]: vorn links, vorn rechts, hinten rechts, hinten links.
static func _create(wheels: PackedVector3Array, look: int) -> CarSpot:
	var back: Vector3 = (wheels[2] + wheels[3] - wheels[0] - wheels[1]).normalized()
	var right: Vector3 = (wheels[1] + wheels[2] - wheels[0] - wheels[3]).normalized()
	var up: Vector3 = back.cross(right).normalized()
	var spot: CarSpot = CarSpot.new()
	spot.model = CarLibrary.model_of(look)
	spot.paint = CarLibrary.paint_of(look)
	spot.place = Transform3D(
		Basis(up.cross(back), up, back), (wheels[0] + wheels[1] + wheels[2] + wheels[3]) * 0.25
	)
	return spot
