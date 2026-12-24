class_name RoadSpot
extends RefCounted
## Stelle auf einer Straße: Strecke entlang der Achse und Abstand zur Seite.

var geometry: RoadGeometry
var distance: float
## Nach rechts positiv.
var offset: float


## Punkt auf der Fahrbahnebene, [param along] Meter weiter und [param side] Meter
## rechts der Achse.
func at(along: float, side: float) -> Vector3:
	return geometry.sample(distance + along, side)


func heading() -> Vector3:
	var step: Vector3 = at(0.5, 0.0) - at(-0.5, 0.0)
	return step.normalized()


## Höhe zum Aufstellen von Gegenständen am Straßenrand oder NAN, wenn die Stelle
## weder auf der Fahrbahn noch auf dem Gehweg liegt.
func standing_height() -> float:
	var segment: RoadSegment = geometry.segment
	var beyond: float = absf(offset) - segment.width * 0.5
	var surface: float = at(0.0, 0.0).y
	if beyond <= 0.0:
		return surface
	var walk: float = segment.sidewalk_right if offset > 0.0 else segment.sidewalk_left
	if beyond <= walk + 0.05:
		return surface + RoadLayer.KERB_HEIGHT + 0.02 * beyond
	return NAN
