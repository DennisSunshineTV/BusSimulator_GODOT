class_name RoadGeometry
extends RefCounted
## Auf die sichtbare Länge gekürzte Mittellinie mit Querrichtungen und Strecke.

var segment: RoadSegment
var character: StreetCharacter
var points: PackedVector3Array = []
## Einheitsvektoren nach rechts, waagerecht.
var sides: PackedVector3Array = []
## Senkrecht zur Fahrbahn, folgt der Steigung.
var ups: PackedVector3Array = []
var distances: PackedFloat32Array = []


static func create(source: RoadSegment) -> RoadGeometry:
	var geometry: RoadGeometry = RoadGeometry.new()
	geometry.segment = source
	geometry.character = StreetCharacter.of(source)
	geometry._trim(source.points, source.start_trim, source.end_trim)
	geometry._orient()
	return geometry


func length() -> float:
	return distances[-1]


func _trim(source: PackedVector3Array, from: float, cut_end: float) -> void:
	var total: float = 0.0
	for index: int in range(1, source.size()):
		total += source[index - 1].distance_to(source[index])
	var to: float = maxf(total - cut_end, from + 0.05)
	var travelled: float = 0.0
	for index: int in range(1, source.size()):
		var a: Vector3 = source[index - 1]
		var b: Vector3 = source[index]
		var part: float = a.distance_to(b)
		if part < 0.001:
			continue
		if points.is_empty() and travelled + part >= from:
			_append(a.lerp(b, (from - travelled) / part))
		if not points.is_empty():
			if travelled + part >= to:
				_append(a.lerp(b, (to - travelled) / part))
				break
			_append(b)
		travelled += part
	if points.size() < 2:
		points = [source[0], source[-1]]
		distances = [0.0, source[0].distance_to(source[-1])]


func _append(point: Vector3) -> void:
	if points.is_empty():
		distances.append(0.0)
	else:
		var step: float = points[-1].distance_to(point)
		if step < 0.02:
			return
		distances.append(distances[-1] + step)
	points.append(point)


func _orient() -> void:
	var last: int = points.size() - 1
	for index: int in points.size():
		var before: Vector3 = points[maxi(index - 1, 0)]
		var after: Vector3 = points[mini(index + 1, last)]
		var direction: Vector3 = (after - before).normalized()
		if index == 0 and not segment.start_tangent.is_zero_approx():
			direction = _with_heading(direction, segment.start_tangent)
		elif index == last and not segment.end_tangent.is_zero_approx():
			direction = _with_heading(direction, segment.end_tangent)
		var side: Vector3 = Vector3(-direction.z, 0.0, direction.x).normalized()
		sides.append(side)
		ups.append(side.cross(direction).normalized())


static func _with_heading(direction: Vector3, heading: Vector2) -> Vector3:
	var flat: float = Vector2(direction.x, direction.z).length()
	return Vector3(heading.x * flat, direction.y, heading.y * flat).normalized()


## Punkt in [param distance] Metern Strecke, [param side] Meter rechts der Achse.
func sample(distance: float, side: float) -> Vector3:
	var index: int = clampi(distances.bsearch(distance), 1, points.size() - 1)
	var length_here: float = maxf(distances[index] - distances[index - 1], 0.001)
	# Über die Enden hinaus wird geradlinig verlängert.
	var share: float = (distance - distances[index - 1]) / length_here
	var center: Vector3 = points[index - 1].lerp(points[index], share)
	return center + sides[index - 1].lerp(sides[index], clampf(share, 0.0, 1.0)) * side


## Querrichtung nach rechts. Zwischen zwei Punkten etwas kürzer als 1, damit der Rand gerade bleibt.
func across(distance: float) -> Vector3:
	var index: int = clampi(distances.bsearch(distance), 1, points.size() - 1)
	var length_here: float = maxf(distances[index] - distances[index - 1], 0.001)
	var share: float = clampf((distance - distances[index - 1]) / length_here, 0.0, 1.0)
	return sides[index - 1].lerp(sides[index], share)
