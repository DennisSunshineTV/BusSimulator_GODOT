class_name RoadGeometry
extends RefCounted
## Auf die sichtbare Länge gekürzte Mittellinie mit Querrichtungen und Strecke.

## In Kurven dreht sich die Mittellinie von Punkt zu Punkt höchstens so weit, sonst sieht man in
## Rand- und Leitlinien Knicke.
const _SMOOTH_TURN: float = deg_to_rad(4.0)
## Schärfere Knicke sind gewollte Ecken.
const _CORNER: float = deg_to_rad(42.0)

var segment: RoadSegment
var character: StreetCharacter
var points: PackedVector3Array = []
## Einheitsvektoren nach rechts, waagerecht.
var sides: PackedVector3Array = []
## Senkrecht zur Fahrbahn, folgt der Steigung.
var ups: PackedVector3Array = []
var distances: PackedFloat32Array = []
## Halbe Fahrbahnbreite je Punkt.
var halves: PackedFloat32Array = []


static func create(source: RoadSegment) -> RoadGeometry:
	var geometry: RoadGeometry = RoadGeometry.new()
	geometry.segment = source
	geometry.character = StreetCharacter.of(source)
	geometry._trim(source.points, source.start_trim, source.end_trim)
	if source.is_drivable():
		geometry._round_curves()
		geometry._refine_tapers()
	geometry._orient()
	for distance: float in geometry.distances:
		geometry.halves.append(source.width_at(distance, geometry.length() - distance) * 0.5)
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


## Ergänzt in Kurven Zwischenpunkte auf einem Bogen durch die vorhandenen Punkte.
func _round_curves() -> void:
	const SHORTEST: float = 1.0
	if length() < SHORTEST:
		return
	var headings: PackedVector2Array = []
	for index: int in points.size():
		var direction: Vector3 = _direction_at(index)
		headings.append(Vector2(direction.x, direction.z).normalized())
	var source: PackedVector3Array = points
	points = []
	distances = []
	_append(source[0])
	for index: int in range(1, source.size()):
		var a: Vector3 = source[index - 1]
		var b: Vector3 = source[index]
		var chord: Vector2 = Vector2(b.x - a.x, b.z - a.z)
		var from: float = headings[index - 1].angle_to(chord)
		var to: float = chord.angle_to(headings[index])
		var parts: int = ceili((absf(from) + absf(to)) / _SMOOTH_TURN)
		if maxf(absf(from), absf(to)) > _CORNER * 0.5:
			parts = 1
		for part: int in range(1, parts):
			var share: float = part / float(parts)
			# Kubischer Bogen mit den Richtungen beider Enden.
			var start: float = share * (1.0 - share) * (1.0 - share)
			var end: float = share * share * (1.0 - share)
			var bow: Vector2 = (
				chord * (start - end) - (headings[index - 1] * start - headings[index] * end) * chord.length()
			)
			var point: Vector3 = a.lerp(b, share)
			_append(Vector3(point.x - bow.x, point.y, point.z - bow.y))
		_append(b)


## Teilt lange Stücke, wo sich die Breite ändert, damit der Rand dort weich verläuft.
func _refine_tapers() -> void:
	const PARTS: float = 6.0
	if segment.start_taper <= 0.0 and segment.end_taper <= 0.0:
		return
	var source: PackedVector3Array = points
	var places: PackedFloat32Array = distances
	points = []
	distances = []
	_append(source[0])
	for index: int in range(1, source.size()):
		var length_here: float = places[index] - places[index - 1]
		var longest: float = length_here
		if places[index - 1] < segment.start_taper:
			longest = minf(longest, segment.start_taper / PARTS)
		if places[index] > places[-1] - segment.end_taper:
			longest = minf(longest, segment.end_taper / PARTS)
		var parts: int = ceili(length_here / longest)
		for part: int in range(1, parts):
			_append(source[index - 1].lerp(source[index], part / float(parts)))
		_append(source[index])


func _direction_at(index: int) -> Vector3:
	var last: int = points.size() - 1
	var direction: Vector3 = (
		points[mini(index + 1, last)] - points[maxi(index - 1, 0)]
	).normalized()
	if index == 0 and not segment.start_tangent.is_zero_approx():
		return _with_heading(direction, segment.start_tangent)
	if index == last and not segment.end_tangent.is_zero_approx():
		return _with_heading(direction, segment.end_tangent)
	return direction


func _orient() -> void:
	for index: int in points.size():
		var direction: Vector3 = _direction_at(index)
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


## Halbe Fahrbahnbreite in [param distance] Metern Strecke.
func half_at(distance: float) -> float:
	var index: int = clampi(distances.bsearch(distance), 1, points.size() - 1)
	var length_here: float = maxf(distances[index] - distances[index - 1], 0.001)
	var share: float = clampf((distance - distances[index - 1]) / length_here, 0.0, 1.0)
	return lerpf(halves[index - 1], halves[index], share)


## Querrichtung nach rechts. Zwischen zwei Punkten etwas kürzer als 1, damit der Rand gerade bleibt.
func across(distance: float) -> Vector3:
	var index: int = clampi(distances.bsearch(distance), 1, points.size() - 1)
	var length_here: float = maxf(distances[index] - distances[index - 1], 0.001)
	var share: float = clampf((distance - distances[index - 1]) / length_here, 0.0, 1.0)
	return sides[index - 1].lerp(sides[index], share)
