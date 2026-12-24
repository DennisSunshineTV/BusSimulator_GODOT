class_name JunctionArm
extends RefCounted
## Straße, die in eine Kreuzung mündet, aus Sicht der Kreuzung.

var segment: RoadSegment
var at_start: bool
## Mittlere Richtung auf den ersten Metern.
var direction: Vector2
var half_width: float
## Gewünschte Kürzung; 0, solange der Abschnitt in keine Kreuzung mündet.
var trim: float = 0.0
## Gehwege von der Kreuzung aus gesehen.
var sidewalk_left: float
var sidewalk_right: float
## Fahrbahnränder und Richtung am gekürzten Ende.
var edge_left: Vector3
var edge_right: Vector3
var outward: Vector2


static func left_of(heading: Vector2) -> Vector2:
	return Vector2(heading.y, -heading.x)


## Kürzt den Abschnitt und bestimmt seine Ecken am neuen Ende.
func set_trim() -> void:
	if at_start:
		segment.start_trim = trim
	else:
		segment.end_trim = trim
	var points: PackedVector3Array = segment.points
	var travelled: float = 0.0
	var count: int = points.size()
	for step: int in range(1, count):
		var a: Vector3 = points[step - 1 if at_start else count - step]
		var b: Vector3 = points[step if at_start else count - step - 1]
		var part: float = a.distance_to(b)
		if travelled + part >= trim or step == count - 1:
			var at: Vector3 = a.lerp(b, clampf((trim - travelled) / maxf(part, 0.001), 0.0, 1.0))
			outward = Vector2(b.x - a.x, b.z - a.z).normalized()
			var left: Vector2 = left_of(outward) * half_width
			edge_left = at + Vector3(left.x, 0.0, left.y)
			edge_right = at - Vector3(left.x, 0.0, left.y)
			return
		travelled += part
