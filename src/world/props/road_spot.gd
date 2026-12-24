class_name RoadSpot
extends RefCounted
## Stelle auf einer Straße: Strecke entlang der Achse und Abstand zur Seite.

var geometry: RoadGeometry
## Nummer in [member WorldIndex.geometries].
var number: int
var distance: float
## Nach rechts positiv.
var offset: float


## Halbe Fahrbahnbreite an dieser Stelle.
func half() -> float:
	return geometry.half_at(distance)


## Punkt auf der Fahrbahnebene, [param along] Meter weiter und [param side] Meter
## rechts der Achse.
func at(along: float, side: float) -> Vector3:
	return geometry.sample(distance + along, side)


func heading() -> Vector3:
	var step: Vector3 = at(0.5, 0.0) - at(-0.5, 0.0)
	return step.normalized()


## Äußerer Rand von Gehweg oder Fahrbahn auf der Seite dieser Stelle.
func walk_edge() -> Vector2:
	var segment: RoadSegment = geometry.segment
	var walk: float = segment.sidewalk_right if offset > 0.0 else segment.sidewalk_left
	var edge: Vector3 = at(0.0, signf(offset) * (half() + walk))
	return Vector2(edge.x, edge.z)


## Höhe zum Aufstellen von Gegenständen am Straßenrand oder NAN, wenn die Stelle
## weder auf der Fahrbahn noch auf dem Gehweg liegt.
func standing_height(kerbs: KerbPlan) -> float:
	var segment: RoadSegment = geometry.segment
	var beyond: float = absf(offset) - half()
	var surface: float = at(0.0, 0.0).y
	if beyond <= 0.0:
		return surface
	var is_right: bool = offset > 0.0
	var usual: float = segment.sidewalk_right if is_right else segment.sidewalk_left
	var walk: float = kerbs.walk_at(number, is_right, distance, usual)
	if beyond <= walk + 0.05:
		var kerb: float = kerbs.height_at(number, is_right, distance)
		return surface + RoadsideMesher.walk_height(walk, kerb, beyond)
	return NAN
