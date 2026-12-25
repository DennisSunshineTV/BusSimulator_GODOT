class_name JunctionRelief
extends RefCounted
## Höhenverlauf einer Kreuzung: Die Hauptstraße läuft mit ruhiger Steigung hindurch, die übrigen
## Straßen schließen neben ihr weich an.


## Einmündung neben der Hauptstraße.
class Branch:
	extends RefCounted
	var mouth: Vector2
	## Linker und rechter Rand der Einmündung.
	var from: Vector2
	var to: Vector2
	var outward: Vector2
	var level: float
	## Steigung von der Kreuzung weg.
	var slope: float
	## -1 links, 1 rechts der Hauptstraße.
	var bank: float

	func distance_to(place: Vector2) -> float:
		return Geometry2D.get_closest_point_to_segment(place, from, to).distance_to(place)

	## Höhe, die die einmündende Straße an dieser Stelle hätte.
	func level_at(place: Vector2) -> float:
		return level - slope * maxf((mouth - place).dot(outward), 0.0)


## Lage zur Hauptstraße.
class Spot:
	extends RefCounted
	var share: float
	## Abstand von der Achse, rechts positiv.
	var lateral: float
	var half: float


const _ROW: float = 1.0
const _STEEPEST: float = 0.05

## Achse der Hauptstraße über die Kreuzung.
var _axis: PackedVector2Array = []
var _half_from: float
var _half_to: float
var _heights: PackedFloat32Array = []
var _branches: Array[Branch] = []


static func create(meeting: JunctionArms) -> JunctionRelief:
	var relief: JunctionRelief = JunctionRelief.new()
	var pair: PackedInt32Array = _main_pair(meeting)
	var from: JunctionArms.Arm = meeting.arms[pair[0]]
	var to: JunctionArms.Arm = meeting.arms[pair[1]]
	relief._lay_axis(from, to)
	for number: int in meeting.arms.size():
		if number in pair:
			continue
		var arm: JunctionArms.Arm = meeting.arms[number]
		var branch: Branch = Branch.new()
		branch.mouth = _flat(arm.place())
		branch.outward = _flat(arm.outward())
		var side: Vector2 = Vector2(-branch.outward.y, branch.outward.x) * arm.half()
		branch.from = branch.mouth - side
		branch.to = branch.mouth + side
		branch.level = arm.place().y
		branch.slope = clampf(_slope_of(arm), -_STEEPEST, _STEEPEST)
		branch.bank = signf(relief._locate(branch.mouth).lateral)
		relief._branches.append(branch)
	return relief


## Die Arme der Hauptstraße, wie schon beim Höhenverlauf; ohne Vorgabe die mit Leitlinien oder die
## beiden, die am ehesten eine bilden.
static func _main_pair(meeting: JunctionArms) -> PackedInt32Array:
	const BEND_COST: float = 1.5
	var known: PackedInt32Array = []
	for number: int in meeting.arms.size():
		var arm: JunctionArms.Arm = meeting.arms[number]
		var ends: int = arm.geometry.segment.get_meta(RoadNetworkBuilder.THROUGH, 0)
		if ends & (2 if arm.at_end else 1):
			known.append(number)
	if known.size() != 2:
		known = meeting.through()
	if not known.is_empty():
		return known
	var best: float = INF
	var result: PackedInt32Array = [0, 1]
	for a: int in meeting.arms.size():
		for b: int in range(a + 1, meeting.arms.size()):
			var bend: float = absf(_flat(-meeting.arms[a].outward()).angle_to(_flat(meeting.arms[b].outward())))
			var cost: float = (
				meeting.arms[a].geometry.segment.rank() + meeting.arms[b].geometry.segment.rank()
				+ bend * BEND_COST
			)
			if cost < best:
				best = cost
				result = [a, b]
	return result


func _lay_axis(from: JunctionArms.Arm, to: JunctionArms.Arm) -> void:
	const FREEDOM: float = 0.08
	var start: Vector3 = from.place()
	var end: Vector3 = to.place()
	var reach: float = start.distance_to(end) / 3.0
	var rows: int = maxi(2, ceili(start.distance_to(end) / _ROW))
	for row: int in rows + 1:
		_axis.append(_flat(start.bezier_interpolate(
			start - from.outward() * reach, end - to.outward() * reach, end, row / float(rows)
		)))
	_half_from = from.half()
	_half_to = to.half()
	var length: float = 0.0
	for row: int in rows:
		length += _axis[row].distance_to(_axis[row + 1])
	# Die Steigungen beider Seiten setzen sich ohne Knick fort.
	var mean: float = (end.y - start.y) / length
	var rise: float = clampf(-_slope_of(from), mean - FREEDOM, mean + FREEDOM) * length
	var fall: float = clampf(_slope_of(to), mean - FREEDOM, mean + FREEDOM) * length
	for row: int in rows + 1:
		var share: float = row / float(rows)
		var rest: float = 1.0 - share
		_heights.append(
			start.y * (1.0 + 2.0 * share) * rest * rest + rise * share * rest * rest
			+ end.y * share * share * (3.0 - 2.0 * share) - fall * share * share * rest
		)


## Steigung einer Straße von der Kreuzung weg.
static func _slope_of(arm: JunctionArms.Arm) -> float:
	const REACH: float = 4.0
	var length: float = arm.geometry.length()
	var reach: float = minf(REACH, length)
	var further: Vector3 = arm.geometry.sample(length - reach if arm.at_end else reach, 0.0)
	return (further.y - arm.place().y) / maxf(reach, 0.1)


func height_at(place: Vector2) -> float:
	const SOFTNESS: float = 0.5
	var spot: Spot = _locate(place)
	var row: float = spot.share * (_heights.size() - 1)
	var first: int = mini(floori(row), _heights.size() - 2)
	var main: float = lerpf(_heights[first], _heights[first + 1], row - first)
	var beyond: float = absf(spot.lateral) - spot.half
	if beyond <= 0.0:
		return main
	var sum: float = 0.0
	var weights: float = 0.0
	for branch: Branch in _branches:
		if branch.bank != signf(spot.lateral):
			continue
		var gap: float = branch.distance_to(place)
		var weight: float = 1.0 / (gap * gap + SOFTNESS) ** 2
		sum += weight * lerpf(
			main, branch.level_at(place), smoothstep(0.0, 1.0, beyond / (beyond + gap))
		)
		weights += weight
	return sum / weights if weights > 0.0 else main


func center_line() -> PackedVector2Array:
	return _axis


func half_width(share: float) -> float:
	return lerpf(_half_from, _half_to, share)


func distance_beside(place: Vector2) -> float:
	var spot: Spot = _locate(place)
	return absf(spot.lateral) - spot.half


func _locate(place: Vector2) -> Spot:
	var spot: Spot = Spot.new()
	var nearest: float = INF
	for row: int in range(1, _axis.size()):
		var a: Vector2 = _axis[row - 1]
		var b: Vector2 = _axis[row]
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(place, a, b)
		var distance: float = closest.distance_to(place)
		if distance < nearest:
			nearest = distance
			spot.share = (row - 1 + a.distance_to(closest) / maxf(a.distance_to(b), 0.001)) / (_axis.size() - 1)
			spot.lateral = distance * (1.0 if (b - a).cross(place - a) >= 0.0 else -1.0)
	spot.half = half_width(spot.share)
	return spot


static func _flat(place: Vector3) -> Vector2:
	return Vector2(place.x, place.z)
