class_name LanePath
extends RefCounted
## Linie durch die Mitte der rechten Fahrspur entlang aufeinanderfolgender Straßenabschnitte.
## Zum Linksabbiegen wechselt sie auf den Abbiegestreifen. Kreuzungen überbrückt ein Bogen.


## Stück einer Straße; [member from] und [member to] zählen in Fahrtrichtung.
class Leg:
	extends RefCounted
	var geometry: RoadGeometry
	var is_forward: bool
	var from: float
	var to: float

	func _init(p_geometry: RoadGeometry, p_is_forward: bool, p_from: float = 0.0, p_to: float = INF) -> void:
		geometry = p_geometry
		is_forward = p_is_forward
		from = p_from
		to = minf(p_to, geometry.length())

	## Punkt [param travelled] Meter in Fahrtrichtung, [param side] Meter rechts der Achse in
	## Richtung der Straßenpunkte.
	func place(travelled: float, side: float) -> Vector3:
		return geometry.sample(travelled if is_forward else geometry.length() - travelled, side)

	func half(travelled: float) -> float:
		return geometry.half_at(travelled if is_forward else geometry.length() - travelled)

	func heading(travelled: float) -> Vector2:
		return LanePath._flat(place(travelled + 0.5, 0.0) - place(travelled - 0.5, 0.0)).normalized()

	## Ob die Straße ohne Kreuzung in den nächsten Abschnitt übergeht.
	func runs_on() -> bool:
		return is_zero_approx(geometry.segment.end_trim if is_forward else geometry.segment.start_trim)


const _STEP: float = 2.0
const _SMOOTHING_PASSES: int = 3
## In Kurven läuft die Hinterachse weiter innen; um die Hälfte davon holt der Bus nach außen aus,
## nach rechts nur so weit, wie bis zum Bordstein Platz ist.
const _WHEELBASE: float = 5.9
const _WIDEST_SWING: float = 1.3
const _KERB_ROOM: float = 0.35
## Ab diesem Winkel gilt es als Abbiegen nach links.
const _LEFT_TURN: float = deg_to_rad(-35.0)
## Länge des Wechsels auf den Abbiegestreifen.
const _LANE_CHANGE: float = 30.0

var points: PackedVector3Array = []
## Tempolimit in km/h je Punkt.
var limits: PackedByteArray = []


## Fahrbare Linie über alle Stücke: geglättet, mit ausholenden Kurven, Abstand zu Gebäuden und
## allen Rädern auf der Fahrbahn.
static func over(legs: Array[Leg], index: WorldIndex) -> LanePath:
	var path: LanePath = LanePath.new()
	for number: int in legs.size():
		path._append(legs[number], _turns_left(legs, number))
	path._smooth()
	path.shift(path._swings())
	LaneFitter.fit(path, index)
	return path


static func _turns_left(legs: Array[Leg], number: int) -> bool:
	while number < legs.size() - 1:
		var leg: Leg = legs[number]
		number += 1
		if leg.runs_on():
			continue
		return leg.heading(leg.to).angle_to(legs[number].heading(legs[number].from)) < _LEFT_TURN
	return false


func _append(leg: Leg, turns_left: bool) -> void:
	var segment: RoadSegment = leg.geometry.segment
	var steps: int = maxi(1, ceili((leg.to - leg.from) / _STEP))
	var change: float = minf(_LANE_CHANGE, (leg.to - leg.from) * 0.6)
	var lane: PackedVector3Array = []
	for step: int in steps + 1:
		var travelled: float = lerpf(leg.from, leg.to, step / float(steps))
		var half: float = leg.half(travelled)
		var side: float = RoadLanes.bus_offset(segment, half, leg.is_forward, false)
		if turns_left:
			side = lerpf(
				side, RoadLanes.bus_offset(segment, half, leg.is_forward, true),
				smoothstep(0.0, change, travelled - leg.from)
			)
		lane.append(leg.place(travelled, side))
	if points.size() > 1:
		_bridge(lane[0], lane[1] - lane[0], segment.speed_limit)
	for point: Vector3 in lane:
		if points.is_empty() or points[-1].distance_to(point) > 0.05:
			points.append(point)
			limits.append(segment.speed_limit)


## Bogen von der letzten Spur in die nächste.
func _bridge(to: Vector3, travel: Vector3, limit: int) -> void:
	const SHORTEST: float = 2.5
	var from: Vector3 = points[-1]
	var chord: Vector3 = to - from
	var length: float = chord.length()
	var start: Vector3 = (from - points[-2]).normalized()
	var end: Vector3 = travel.normalized()
	if length < SHORTEST or chord.dot(start) < 0.0 or chord.dot(end) < 0.0:
		return
	var pull: float = arc_pull(length, start.angle_to(end))
	var steps: int = maxi(2, ceili(length / _STEP))
	for step: int in range(1, steps):
		points.append(arc_point(from, to, start * pull, end * pull, step / float(steps)))
		limits.append(limit)


## Mit dieser Tangentenlänge wird ein kubischer Bogen, der um [param turn] dreht, kreisförmig.
static func arc_pull(length: float, turn: float) -> float:
	return length if turn < 0.05 else length * 2.0 * tan(turn * 0.25) / sin(turn * 0.5)


## Punkt auf einem kubischen Bogen mit den Tangenten [param leaving] und [param arriving].
static func arc_point(
	from: Vector3, to: Vector3, leaving: Vector3, arriving: Vector3, share: float
) -> Vector3:
	var rest: float = 1.0 - share
	return (
		from.lerp(to, share * share * (3.0 - 2.0 * share)) + leaving * share * rest * rest
		- arriving * share * share * rest
	)


## Waagerechte Lage eines Punkts.
func place(index: int) -> Vector2:
	return _flat(points[index])


## Waagerechte Richtung der Linie an einem Punkt.
func heading(index: int) -> Vector2:
	return _flat(points[mini(index + 1, points.size() - 1)] - points[maxi(index - 1, 0)]).normalized()


static func _flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)


## Gleicht seitliche Sprünge aus, wo sich die Breite der Straße ändert.
func _smooth() -> void:
	for _pass: int in _SMOOTHING_PASSES:
		var before: Vector3 = points[0]
		for index: int in range(1, points.size() - 1):
			var here: Vector3 = points[index]
			points[index] = (before + here * 2.0 + points[index + 1]) * 0.25
			before = here


## Versetzt jeden Punkt um seinen Betrag nach rechts, bei negativem nach links. Übergänge
## werden weich.
func shift(amounts: PackedFloat32Array) -> void:
	const REACH: int = 3
	var moved: PackedVector3Array = points.duplicate()
	for index: int in range(1, points.size() - 1):
		var first: int = maxi(index - REACH, 0)
		var last: int = mini(index + REACH, points.size() - 1)
		var sum: float = 0.0
		for near: int in range(first, last + 1):
			sum += amounts[near]
		moved[index] += _right_at(index) * (sum / (last - first + 1.0))
	points = moved


func _right_at(index: int) -> Vector3:
	var along: Vector2 = heading(index)
	return Vector3(-along.y, 0.0, along.x)


func _swings() -> PackedFloat32Array:
	const REACH: int = 2
	var result: PackedFloat32Array = []
	result.resize(points.size())
	for index: int in range(REACH, points.size() - REACH):
		var before: Vector3 = points[index] - points[index - REACH]
		var after: Vector3 = points[index + REACH] - points[index]
		var turn: float = _flat(before).angle_to(_flat(after))
		var curvature: float = turn * 2.0 / maxf(before.length() + after.length(), 1.0)
		result[index] = clampf(
			-curvature * _WHEELBASE * _WHEELBASE * 0.5, -_WIDEST_SWING, _KERB_ROOM
		)
	return _widened(result, 3)


## Hält den größten Versatz [param reach] Punkte vorher und nachher.
static func _widened(amounts: PackedFloat32Array, reach: int) -> PackedFloat32Array:
	var result: PackedFloat32Array = []
	for number: int in amounts.size():
		var most: float = 0.0
		var least: float = 0.0
		for near: int in range(maxi(number - reach, 0), mini(number + reach + 1, amounts.size())):
			most = maxf(most, amounts[near])
			least = minf(least, amounts[near])
		# Wo es von beiden Seiten eng wird, geht es in der Mitte hindurch.
		result.append(most + least if is_zero_approx(most * least) else (most + least) * 0.5)
	return result
