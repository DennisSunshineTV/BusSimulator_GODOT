class_name PathTrimmer
extends RefCounted
## Lässt Wege am Straßenrand enden statt auf der Fahrbahnmitte.
##
## In OpenStreetMap reichen Wege bis zur Mittellinie der Straße. Mit eigener
## Steigung und eigenen Banketten lägen sie sonst auf der Fahrbahn. Zwischen dem
## geraden Wegende und dem meist schrägen Straßenrand vermittelt eine Mündung.

const _STEP: float = 0.25
const _LONGEST_TRIM: float = 80.0
## Strecke, auf der sich der Weg der Straßenhöhe angleicht.
const _BLEND: float = 10.0

var _segments: Array[RoadSegment]
var _pavement: PavementIndex
## Zahl der Abschnitte je Knoten.
var _uses: Dictionary[int, int] = {}


func _init(segments: Array[RoadSegment], junctions: Array[RoadJunction]) -> void:
	_segments = segments
	_pavement = PavementIndex.new(segments, junctions)
	for segment: RoadSegment in segments:
		for node: int in [segment.start_node, segment.end_node] as Array[int]:
			_uses[node] = _uses.get(node, 0) + 1


## Setzt die Rampen an freien Enden auf das fertige Gelände.
func settle_ramps(ground: GroundBuilder) -> void:
	const BELOW_GROUND: float = 0.05
	for segment: RoadSegment in _segments:
		if segment.is_drivable():
			continue
		for mouth: PackedVector3Array in [
			segment.start_mouth if segment.start_trim <= 0.0 else PackedVector3Array(),
			segment.end_mouth if segment.end_trim <= 0.0 else PackedVector3Array()
		] as Array[PackedVector3Array]:
			for corner: int in mouth.size():
				mouth[corner].y = ground.height_at(Vector2(mouth[corner].x, mouth[corner].z)) - BELOW_GROUND


## Kürzt alle Wege und liefert die verbleibenden Abschnitte.
func trim() -> Array[RoadSegment]:
	var result: Array[RoadSegment] = []
	for segment: RoadSegment in _segments:
		if segment.is_drivable():
			result.append(segment)
			continue
		var total: float = segment.length()
		segment.start_trim = _trim_end(segment, false)
		segment.end_trim = _trim_end(segment, true)
		if segment.start_trim + segment.end_trim < total - 0.5:
			segment.start_mouth = _mouth_of(segment, false)
			segment.end_mouth = _mouth_of(segment, true)
			result.append(segment)
	return result


func _trim_end(segment: RoadSegment, from_end: bool) -> float:
	var line: PackedVector3Array = segment.points.duplicate()
	if from_end:
		line.reverse()
	var walked: float = 0.0
	var surface: float = NAN
	while walked < minf(segment.length(), _LONGEST_TRIM):
		var height: float = _pavement.height_at(_along(line, walked))
		if is_nan(height):
			break
		surface = height
		walked += _STEP
	if is_nan(surface):
		return 0.0
	walked = _clear_corners(line, walked, segment.width * 0.5)
	var shift: float = surface - _along(line, walked).y
	var travelled: float = 0.0
	for index: int in line.size():
		if index > 0:
			travelled += line[index - 1].distance_to(line[index])
		var share: float = 1.0 - smoothstep(walked, walked + _BLEND, travelled)
		var target: int = line.size() - 1 - index if from_end else index
		var point: Vector3 = segment.points[target]
		# Innerhalb der Straße liegt der Weg flach auf deren Höhe.
		point.y = surface if travelled <= walked else point.y + shift * share
		segment.points[target] = point
	return walked


## Schräg einmündende Wege enden erst dort, wo auch ihre Ecken neben der Straße liegen. Läuft
## ein Weg dicht an der Straße entlang, bleibt es bei [param walked].
func _clear_corners(line: PackedVector3Array, walked: float, half: float) -> float:
	var longest: float = minf(walked + half * 3.0 + 1.0, _length_of(line) - 1.0)
	var at: float = walked
	while at < longest:
		var place: Vector3 = _along(line, at)
		var ahead: Vector3 = _along(line, at + 0.4) - _along(line, at - 0.4)
		var across: Vector3 = Vector3(-ahead.z, 0.0, ahead.x).normalized() * half
		if is_nan(_pavement.height_at(place - across)) and is_nan(_pavement.height_at(place + across)):
			return at
		at += _STEP
	return walked


## Linker und rechter Punkt, an dem der Weg auf die Straße trifft; an freien Enden der Fuß einer
## kurzen Rampe auf das Gelände. Leer, wo ein anderer Weg weiterführt.
func _mouth_of(segment: RoadSegment, at_end: bool) -> PackedVector3Array:
	const RAMP_LENGTH: float = 0.9
	const RAMP_DEPTH: float = 0.4
	var is_cut: bool = (segment.end_trim if at_end else segment.start_trim) > 0.0
	if not is_cut and _uses[segment.end_node if at_end else segment.start_node] > 1:
		return []
	var path: RoadGeometry = RoadGeometry.create(segment)
	var end: Vector3 = path.points[-1 if at_end else 0]
	var side: Vector3 = path.sides[-1 if at_end else 0]
	var heading: Vector3 = Vector3(side.z, 0.0, -side.x) * (1.0 if at_end else -1.0)
	var corners: PackedVector3Array = [end - side * segment.width * 0.5, end + side * segment.width * 0.5]
	var reached: PackedVector3Array = []
	var gaps: PackedFloat32Array = []
	for corner: Vector3 in corners:
		var hit: Vector3 = _hit(corner, heading) if is_cut else Vector3.INF
		reached.append(hit)
		gaps.append(corner.distance_to(hit) if hit.is_finite() else INF)
	if not (reached[0].is_finite() or reached[1].is_finite()):
		var foot: Vector3 = heading * RAMP_LENGTH + Vector3.DOWN * RAMP_DEPTH
		return [corners[0] + foot, corners[1] + foot]
	for index: int in 2:
		if not reached[index].is_finite():
			var level: float = reached[1 - index].y
			reached[index] = corners[index] + heading * gaps[1 - index]
			reached[index].y = level
	return reached


## Erster Punkt auf befestigtem Grund in Richtung [param heading], knapp unter dessen Oberfläche.
func _hit(from: Vector3, heading: Vector3) -> Vector3:
	const FARTHEST: float = 6.0
	const STEP: float = 0.05
	const OVERLAP: float = 0.06
	const DROP: float = 0.012
	var travelled: float = 0.0
	while travelled < FARTHEST:
		var place: Vector3 = from + heading * travelled
		var height: float = _pavement.height_at(place)
		if not is_nan(height):
			place += heading * OVERLAP
			return Vector3(place.x, height - DROP, place.z)
		travelled += STEP
	return Vector3.INF


static func _length_of(line: PackedVector3Array) -> float:
	var total: float = 0.0
	for index: int in range(1, line.size()):
		total += line[index - 1].distance_to(line[index])
	return total


static func _along(line: PackedVector3Array, distance: float) -> Vector3:
	var travelled: float = 0.0
	for index: int in range(1, line.size()):
		var part: float = line[index - 1].distance_to(line[index])
		if travelled + part >= distance and part > 0.001:
			return line[index - 1].lerp(line[index], (distance - travelled) / part)
		travelled += part
	return line[-1]
