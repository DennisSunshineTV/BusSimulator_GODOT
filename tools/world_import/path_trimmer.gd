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
## Knoten eines Wegendes, das erst beim Teilen auf einer Straße entstanden ist.
const _ON_ROAD: int = -1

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
	var cuts: Array[PackedFloat32Array] = []
	cuts.resize(_segments.size())
	var search: Callable = func(number: int) -> void:
		if not _segments[number].is_drivable():
			cuts[number] = _crossings_on(_segments[number])
	WorkerThreadPool.wait_for_group_task_completion(
		WorkerThreadPool.add_group_task(search, _segments.size())
	)
	var result: Array[RoadSegment] = []
	for number: int in _segments.size():
		if _segments[number].is_drivable():
			result.append(_segments[number])
			continue
		for part: RoadSegment in _split(_segments[number], cuts[number]):
			var total: float = part.length()
			part.start_trim = _trim_end(part, false)
			part.end_trim = _trim_end(part, true)
			if part.start_trim + part.end_trim < total - 0.5:
				part.start_mouth = _mouth_of(part, false)
				part.end_mouth = _mouth_of(part, true)
				_duck_under_road(part, false)
				_duck_under_road(part, true)
				result.append(part)
	return result


## Teilt einen Weg mitten auf jeder Straße, die er unterwegs ohne gemeinsamen Punkt überquert.
static func _split(segment: RoadSegment, cuts: PackedFloat32Array) -> Array[RoadSegment]:
	if cuts.is_empty():
		return [segment]
	var parts: Array[RoadSegment] = []
	var from: float = 0.0
	for number: int in cuts.size() + 1:
		var to: float = cuts[number] if number < cuts.size() else segment.length()
		var part: RoadSegment = segment.duplicate()
		part.points = _between(segment.points, from, to)
		if number > 0:
			part.start_node = _ON_ROAD
		if number < cuts.size():
			part.end_node = _ON_ROAD
		parts.append(part)
		from = to
	return parts


static func _between(line: PackedVector3Array, from: float, to: float) -> PackedVector3Array:
	const SPECK: float = 0.05
	var result: PackedVector3Array = [_along(line, from)]
	var travelled: float = 0.0
	for index: int in range(1, line.size()):
		travelled += line[index - 1].distance_to(line[index])
		if travelled > from + SPECK and travelled < to - SPECK:
			result.append(line[index])
	result.append(_along(line, to))
	return result


## Strecken bis zu den Stellen, an denen der Weg unterwegs eine Straße überquert.
func _crossings_on(segment: RoadSegment) -> PackedFloat32Array:
	const STEP: float = 1.0
	var line: PackedVector3Array = segment.points
	var result: PackedFloat32Array = []
	var covered: PackedFloat32Array = []
	var was_free: bool = false
	var travelled: float = 0.0
	for index: int in range(1, line.size()):
		var length: float = line[index - 1].distance_to(line[index])
		var steps: int = maxi(1, ceili(length / STEP))
		for step: int in range(1, steps + 1):
			var share: float = step / float(steps)
			if is_nan(_pavement.height_at(line[index - 1].lerp(line[index], share))):
				if covered.size() > 1:
					result.append(covered[floori(covered.size() * 0.5)])
				covered.clear()
				was_free = true
			elif was_free:
				covered.append(travelled + length * share)
		travelled += length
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


## Wo ein Weg spitz einmündet, überlappt er den Fahrbahnrand. Dort verläuft er knapp darunter,
## damit an der Überlappung keine Kante auf der Fahrbahn steht.
func _duck_under_road(segment: RoadSegment, from_end: bool) -> void:
	const STEP: float = 1.0
	const DEPTH: float = 0.06
	const FREE_STEPS: int = 4
	var at: float = segment.end_trim if from_end else segment.start_trim
	if at <= 0.0:
		return
	var line: PackedVector3Array = segment.points.duplicate()
	if from_end:
		line.reverse()
	var last: float = _length_of(line) - (segment.start_trim if from_end else segment.end_trim)
	var distances: PackedFloat32Array = []
	var places: PackedVector3Array = []
	var free: int = 0
	while at < last and free < FREE_STEPS:
		var place: Vector3 = _along(line, at)
		var ahead: Vector3 = _along(line, at + 0.3) - _along(line, at - 0.3)
		var across: Vector3 = Vector3(-ahead.z, 0.0, ahead.x).normalized() * segment.width * 0.5
		var level: float = INF
		for edge: Vector3 in [place - across, place + across] as Array[Vector3]:
			var height: float = _pavement.height_at(edge)
			if not is_nan(height):
				level = minf(level, height - DEPTH)
		free += 1
		if level < place.y:
			distances.append(at)
			places.append(Vector3(place.x, level, place.z))
			free = 0
		at += STEP
	if places.is_empty():
		return
	var result: PackedVector3Array = []
	var next: int = 0
	var travelled: float = 0.0
	for index: int in line.size():
		var point: Vector3 = line[index]
		if index > 0:
			travelled += line[index - 1].distance_to(point)
		while next < places.size() and distances[next] < travelled:
			result.append(places[next])
			next += 1
		if next > 0 and next < places.size():
			point.y = minf(point.y, places[next].y)
		result.append(point)
	if from_end:
		result.reverse()
	segment.points = result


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
