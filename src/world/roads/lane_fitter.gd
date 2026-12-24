class_name LaneFitter
extends RefCounted
## Verschiebt eine Fahrlinie seitlich, bis ein Bus sie befahren kann: Kein Bogen ist enger als sein
## Wendekreis, alle Räder bleiben auf der Fahrbahn, und die Karosserie streift weder Hauswände
## noch Zäune.

const _WHEELBASE: float = 5.9
## Überhang vor der Vorder- und hinter der Hinterachse.
const _NOSE: float = 2.6
const _TAIL: float = 3.3
## Halbe Spurweite samt Reifen und Platz bis zum Bordstein.
const _WHEEL_ROOM: float = 1.2 + 0.2
## Der Überhang darf ein Stück über den Bordstein ragen.
const _OVERHANG_ROOM: float = BusSpec.WIDTH * 0.5 - 0.4
const _WALL_ROOM: float = BusSpec.WIDTH * 0.5 + 0.4
## Engster Bogen der Vorderachse, mit etwas Reserve zum Volleinschlag.
const _TIGHTEST: float = 9.0
const _ROUNDS: int = 20
## So viele Punkte vor und hinter einer engen Stelle gleicht die Linie aus.
const _EASE: int = 2
const _NEIGHBORHOOD: int = 10

var _bed: RoadBed
var _lane: LanePath
## Nötiger Versatz nach rechts und nach links je Punkt.
var _to_right: PackedFloat32Array = []
var _to_left: PackedFloat32Array = []


static func fit(lane: LanePath, index: WorldIndex) -> void:
	var fitter: LaneFitter = LaneFitter.new()
	fitter._lane = lane
	fitter._bed = RoadBed.around(index, lane.points)
	var active: PackedByteArray = []
	active.resize(lane.points.size())
	active.fill(1)
	for _round: int in _ROUNDS:
		var is_sharp: bool = fitter._relax()
		if not fitter._measure(active) and not is_sharp:
			return
		lane.shift(fitter._balance())
		active = fitter._around_tight_spots()


## Streckt Bögen, die enger sind, als der Bus lenken kann. Dabei holt die Linie davor und danach
## weiter aus.
func _relax() -> bool:
	const PASSES: int = 40
	const REACH: int = 14
	const SOFTNESS: float = 0.6
	const EVENLY: int = 4
	var bends: PackedInt32Array = []
	for number: int in range(1, _lane.points.size() - 1):
		if absf(_excess(number)) > 0.0:
			bends.append(number)
	var from: int = 0
	while from < bends.size():
		var to: int = from
		while to + 1 < bends.size() and bends[to + 1] - bends[to] <= REACH * 2:
			to += 1
		var first: int = maxi(bends[from] - REACH, 2)
		var last: int = mini(bends[to] + REACH, _lane.points.size() - 3)
		for turn: int in PASSES:
			if turn % EVENLY == 0:
				_even_out(first - 1, last + 1)
			for number: int in range(first, last + 1):
				var excess: float = _excess(number)
				if excess == 0.0:
					continue
				var before: Vector3 = _lane.points[number - 1]
				var after: Vector3 = _lane.points[number + 1]
				var along: Vector2 = Vector2(after.x - before.x, after.z - before.z)
				var move: Vector2 = Vector2(-along.y, along.x) * excess * SOFTNESS / 6.0
				_nudge(number, move)
				_nudge(number - 1, -move * 0.5)
				_nudge(number + 1, -move * 0.5)
		from = to + 1
	return not bends.is_empty()


## Verteilt die Punkte zwischen zwei Stellen gleichmäßig auf der Linie. Beim Strecken rücken sie
## sonst zusammen.
func _even_out(first: int, last: int) -> void:
	var source: PackedVector3Array = _lane.points.slice(first, last + 1)
	var travelled: PackedFloat32Array = [0.0]
	for number: int in range(1, source.size()):
		travelled.append(
			travelled[-1] + _lane.place(first + number).distance_to(_lane.place(first + number - 1))
		)
	var piece: int = 1
	for number: int in range(1, source.size() - 1):
		var target: float = travelled[-1] * number / (source.size() - 1.0)
		while travelled[piece] < target:
			piece += 1
		_lane.points[first + number] = source[piece - 1].lerp(
			source[piece], inverse_lerp(travelled[piece - 1], travelled[piece], target)
		)


func _nudge(number: int, move: Vector2) -> void:
	_lane.points[number] += Vector3(move.x, 0.0, move.y)


## Um so viel knickt die Linie an einem Punkt stärker, als es der Wendekreis erlaubt; nach
## rechts positiv.
func _excess(number: int) -> float:
	var before: Vector2 = _lane.place(number) - _lane.place(number - 1)
	var after: Vector2 = _lane.place(number + 1) - _lane.place(number)
	var turn: float = before.angle_to(after)
	var most: float = (before.length() + after.length()) * 0.5 / _TIGHTEST
	return turn - clampf(turn, -most, most)


## Fährt die Linie ab und merkt sich, wo der Bus mehr Platz braucht.
func _measure(active: PackedByteArray) -> bool:
	var count: int = _lane.points.size()
	_to_right.resize(count)
	_to_left.resize(count)
	_to_right.fill(0.0)
	_to_left.fill(0.0)
	var is_tight: bool = false
	var rear: Vector2 = _lane.place(0) - _lane.heading(0) * _WHEELBASE
	for number: int in count:
		var front: Vector2 = _lane.place(number)
		var body: Vector2 = (front - rear).normalized()
		rear = front - body * _WHEELBASE
		if active[number] == 0:
			continue
		var right: Vector2 = Vector2(-body.y, body.x)
		# Achsen und Überhänge rücken mit, wenn die Linie an ihrer Stelle rückt.
		is_tight = _check(number, front + body * _NOSE, right, _OVERHANG_ROOM) or is_tight
		is_tight = _check(number, front, right, _WHEEL_ROOM) or is_tight
		is_tight = _check(number - 3, rear, right, _WHEEL_ROOM) or is_tight
		is_tight = _check(number - 5, rear - body * _TAIL, right, _OVERHANG_ROOM) or is_tight
	return is_tight


func _check(number: int, place: Vector2, right: Vector2, room: float) -> bool:
	if number < 0:
		return false
	var move: float = _bed.to_road(place, right, room)
	var missing: Vector2 = _bed.missing_room(place, right, _WALL_ROOM)
	_to_right[number] = maxf(_to_right[number], maxf(move, missing.x))
	_to_left[number] = maxf(_to_left[number], maxf(-move, missing.y))
	return not is_zero_approx(move) or missing != Vector2.ZERO


## Versatz je Punkt. Wo es von beiden Seiten eng wird, geht es in der Mitte hindurch.
func _balance() -> PackedFloat32Array:
	var result: PackedFloat32Array = []
	var count: int = _to_right.size()
	for number: int in count:
		var most: float = 0.0
		var least: float = 0.0
		for near: int in range(maxi(number - _EASE, 0), mini(number + _EASE + 1, count)):
			most = maxf(most, _to_right[near])
			least = maxf(least, _to_left[near])
		result.append((most - least) * (0.5 if most > 0.0 and least > 0.0 else 1.0))
	return result


func _around_tight_spots() -> PackedByteArray:
	var result: PackedByteArray = []
	result.resize(_to_right.size())
	for number: int in _to_right.size():
		if _to_right[number] > 0.0 or _to_left[number] > 0.0:
			for near: int in range(
				maxi(number - _NEIGHBORHOOD, 0), mini(number + _NEIGHBORHOOD + 1, result.size())
			):
				result[near] = 1
	return result
