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


## Äußerer Rand von Gehweg oder Fahrbahn auf der Seite dieser Stelle.
func walk_edge() -> Vector2:
	var segment: RoadSegment = geometry.segment
	var walk: float = segment.sidewalk_right if offset > 0.0 else segment.sidewalk_left
	var edge: Vector3 = at(0.0, signf(offset) * (segment.width * 0.5 + walk))
	return Vector2(edge.x, edge.z)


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
