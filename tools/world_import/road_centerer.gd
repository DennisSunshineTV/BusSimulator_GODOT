class_name RoadCenterer
extends RefCounted
## Rückt Straßen von Häusern ab, die zu dicht an der Mittellinie stehen. Die Karte zeichnet Straßen
## im Ort oft nur ungefähr ein; gegenüber ist meist noch Platz.

const _REACH: float = 12.0
## Wände bis zu dieser Strecke vor und hinter einem Punkt liegen neben ihm.
const _BESIDE: float = 2.0
## Größter seitlicher Versatz je Meter Strecke.
const _STEEPEST: float = 0.16
const _SHORTEST_RAMP: float = 8.0

var _walls: EdgeIndex


func _init(walls: EdgeIndex) -> void:
	_walls = walls


## Schafft beiderseits der Achse [param room] Meter Platz, soweit die Bebauung ihn hergibt. Die
## Enden bleiben, denn dort treffen andere Straßen an.
func center(segment: RoadSegment, room: float) -> void:
	const ROUNDS: int = 2
	for _round: int in ROUNDS:
		var shifts: PackedFloat32Array = _wanted_shifts(segment.points, room)
		if shifts.count(0.0) == shifts.size():
			return
		_move(segment, _spread(segment.points, shifts))


## Je Punkt der Weg nach rechts, den er abrücken müsste.
func _wanted_shifts(points: PackedVector3Array, room: float) -> PackedFloat32Array:
	const SPECK: float = 0.02
	var result: PackedFloat32Array = []
	for index: int in points.size():
		var free: Vector2 = _free_beside(_flat(points[index]), _heading(points, index))
		var shift: float = 0.0
		if minf(free.x, free.y) < room - SPECK:
			var most: float = absf(free.y - free.x) * 0.5
			shift = minf(room - minf(free.x, free.y), most) * signf(free.y - free.x)
		result.append(shift)
	return result


## Freier Platz bis zur nächsten Wand links (x) und rechts (y) einer Stelle.
func _free_beside(place: Vector2, heading: Vector2) -> Vector2:
	var free: Vector2 = Vector2(_REACH, _REACH)
	var right: Vector2 = Vector2(-heading.y, heading.x)
	for edge: int in _walls.near(place, _REACH):
		var a: Vector2 = _walls.starts[edge] - place
		var b: Vector2 = _walls.ends[edge] - place
		var from: Vector2 = Vector2(a.dot(heading), a.dot(right))
		var to: Vector2 = Vector2(b.dot(heading), b.dot(right))
		if from.x > to.x:
			var swap: Vector2 = from
			from = to
			to = swap
		if to.x < -_BESIDE or from.x > _BESIDE:
			continue
		var length: float = maxf(to.x - from.x, 0.001)
		var near: float = lerpf(from.y, to.y, clampf((-_BESIDE - from.x) / length, 0.0, 1.0))
		var far: float = lerpf(from.y, to.y, clampf((_BESIDE - from.x) / length, 0.0, 1.0))
		if signf(near) != signf(far):
			# Hier führt die Straße in ein Haus oder unter ihm hindurch.
			return Vector2(_REACH, _REACH)
		if near > 0.0:
			free.y = minf(free.y, minf(near, far))
		else:
			free.x = minf(free.x, -maxf(near, far))
	return free


## Verteilt die Versätze sanft auf die Strecke davor und dahinter.
static func _spread(points: PackedVector3Array, shifts: PackedFloat32Array) -> PackedFloat32Array:
	const LEAST_ROOM_AT_END: float = 4.0
	const END_SHARE: float = 6.0
	var distances: PackedFloat32Array = RoadEdge.distances_along(points)
	var result: PackedFloat32Array = []
	for index: int in points.size():
		var right: float = 0.0
		var left: float = 0.0
		for source: int in points.size():
			var shift: float = shifts[source]
			var ramp: float = maxf(_SHORTEST_RAMP, absf(shift) * PI * 0.5 / _STEEPEST)
			var gap: float = absf(distances[source] - distances[index])
			if shift == 0.0 or gap >= ramp:
				continue
			var part: float = shift * (0.5 + 0.5 * cos(PI * gap / ramp))
			right = maxf(right, part)
			left = minf(left, part)
		var total: float = right + left
		var to_end: float = minf(distances[index], distances[-1] - distances[index])
		result.append(total * smoothstep(0.0, maxf(LEAST_ROOM_AT_END, absf(total) * END_SHARE), to_end))
	return result


static func _move(segment: RoadSegment, shifts: PackedFloat32Array) -> void:
	var points: PackedVector3Array = segment.points
	var moved: PackedVector3Array = points.duplicate()
	for index: int in points.size():
		var heading: Vector2 = _heading(points, index)
		moved[index] += Vector3(-heading.y, 0.0, heading.x) * shifts[index]
	segment.points = moved


static func _heading(points: PackedVector3Array, index: int) -> Vector2:
	return (
		_flat(points[mini(index + 1, points.size() - 1)]) - _flat(points[maxi(index - 1, 0)])
	).normalized()


static func _flat(place: Vector3) -> Vector2:
	return Vector2(place.x, place.z)
