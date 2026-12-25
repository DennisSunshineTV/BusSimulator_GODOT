class_name LaneFitter
extends RefCounted
## Verschiebt eine Fahrlinie seitlich, bis ein Bus sie befahren kann: Kein Bogen ist enger als sein
## Wendekreis, alle Räder bleiben auf der Fahrbahn, und die Karosserie streift weder Hauswände
## noch Zäune. Wo Platz ist, holt sie weiter aus, damit auch die hinteren Wagen der Gelenkbusse
## nicht über die Ecken fahren.

const _WHEELBASE: float = 5.9
## Überhang vor der Vorder- und hinter der Hinterachse.
const _NOSE: float = 2.6
const _TAIL: float = 3.3
## Halbe Spurweite samt Reifen und Platz bis zum Bordstein.
const _RESERVE: float = 0.2
const _WHEEL_ROOM: float = 1.2 + _RESERVE
## Der Überhang darf ein Stück über den Bordstein ragen.
const _OVERHANG_ROOM: float = BusSpec.WIDTH * 0.5 - 0.4
const _WALL_ROOM: float = BusSpec.WIDTH * 0.5 + 0.4
## Engster Bogen der Vorderachse, mit etwas Reserve zum Volleinschlag.
const _TIGHTEST: float = 9.0
const _ROUNDS: int = 20
## So viele Punkte vor und hinter einer engen Stelle gleicht die Linie aus.
const _EASE: int = 2
const _NEIGHBORHOOD: int = 10
const _SHORT_BUSES: Array[BusSpec.Id] = [BusSpec.Id.SOLO, BusSpec.Id.COACH]
const _LONG_BUSES: Array[BusSpec.Id] = [BusSpec.Id.ARTICULATED, BusSpec.Id.DOUBLE_ARTICULATED]
## So viele Punkte vorher stehen alle Wagen eines Gelenkbusses auf der Linie.
const _RUN_UP: int = 20

var _bed: RoadBed
var _lane: LanePath
## Bereich der Linie, der gerade angepasst wird.
var _first: int
var _last: int
## Nötiger Versatz nach rechts und nach links je Punkt.
var _to_right: PackedFloat32Array = []
var _to_left: PackedFloat32Array = []


static func fit(lane: LanePath, index: WorldIndex) -> void:
	var fitter: LaneFitter = LaneFitter.new()
	fitter._lane = lane
	fitter._bed = RoadBed.around(index, lane.points)
	fitter._last = lane.points.size() - 1
	fitter._settle()
	for corner: Vector2i in fitter._cut_corners():
		fitter._swing_wider(corner)


func _settle() -> void:
	var active: PackedByteArray = []
	active.resize(_lane.points.size())
	active.fill(1)
	for _round: int in _ROUNDS:
		var is_sharp: bool = _relax()
		if not _measure(active) and not is_sharp:
			return
		_lane.shift(_balance())
		active = _around_tight_spots()


## Bereiche, in denen die hinteren Wagen neben die Fahrbahn geraten.
func _cut_corners() -> Array[Vector2i]:
	const LEAST: float = 0.05
	const APART: int = 15
	var numbers: PackedInt32Array = []
	for which: BusSpec.Id in _LONG_BUSES:
		var track: SweptPath = _track(which, 0)
		for number: int in range(1, _lane.points.size()):
			track.advance(_lane.place(number))
			if number > _RUN_UP and _miss(track) > LEAST:
				numbers.append(number)
	numbers.sort()
	var result: Array[Vector2i] = []
	for number: int in numbers:
		if result.is_empty() or number - result[-1].y > APART:
			result.append(Vector2i(number, number))
		result[-1].y = number
	return result


## Lässt die Linie rund um eine Ecke weiter ausholen: Von mehreren Bögen bleibt der, der den
## Gelenkbussen am meisten hilft und den übrigen Bussen nicht schadet.
func _swing_wider(corner: Vector2i) -> void:
	const PLACES: Array[int] = [-8, -4, 0, 4]
	const REACHES: Array[int] = [5, 9]
	const AMOUNTS: Array[float] = [-0.8, -0.4, 0.4, 0.8]
	const ATTEMPTS: int = 6
	const HARMLESS: float = 0.05
	const WORTHWHILE: float = 0.1
	_first = maxi(corner.x - _RUN_UP, 1)
	_last = mini(corner.y + _RUN_UP, _lane.points.size() - 2)
	var middle: int = roundi((corner.x + corner.y) * 0.5)
	var allowed: float = _strain(_SHORT_BUSES) + HARMLESS
	var least: float = _strain(_LONG_BUSES)
	for _attempt: int in ATTEMPTS:
		if least < WORTHWHILE:
			return
		var start: PackedVector3Array = _lane.points
		var best: PackedVector3Array = start
		for place: int in PLACES:
			for reach: int in REACHES:
				for amount: float in AMOUNTS:
					_lane.points = start.duplicate()
					_lane.shift(_bow(middle + place, reach, amount))
					_relax()
					var strain: float = _strain(_LONG_BUSES)
					if strain < least - WORTHWHILE and _strain(_SHORT_BUSES) <= allowed:
						least = strain
						best = _lane.points
		_lane.points = best
		if best == start:
			return


## Versatz nach rechts, der rund um einen Punkt weich an- und abschwillt.
func _bow(middle: int, reach: int, amount: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = []
	result.resize(_lane.points.size())
	for number: int in range(maxi(middle - reach, _first), mini(middle + reach, _last) + 1):
		result[number] = amount * (0.5 + 0.5 * cos(PI * (number - middle) / reach))
	return result


## Wie weit diese Busse im Bereich insgesamt neben die Fahrbahn geraten, an Wände stoßen und
## enger lenken müssten, als sie können.
func _strain(buses: Array[BusSpec.Id]) -> float:
	const SHARPNESS: float = 10.0
	var total: float = 0.0
	for which: BusSpec.Id in buses:
		var start: int = maxi(_first - _RUN_UP, 0)
		var track: SweptPath = _track(which, start)
		for number: int in range(start + 1, mini(_last + _RUN_UP, _lane.points.size() - 1)):
			track.advance(_lane.place(number))
			if number >= _first:
				total += _miss(track) + absf(_excess(number)) * SHARPNESS
	return total


func _track(which: BusSpec.Id, start: int) -> SweptPath:
	return SweptPath.new(BusSpec.create(which), _lane.place(start), _lane.heading(start))


## Wie weit die Räder gerade neben der Fahrbahn stehen und wie viel Platz bis zur nächsten Wand fehlt.
## Zu wenig Reserve bis zum Bordstein zählt nur schwach.
func _miss(track: SweptPath) -> float:
	const HALF_BODY: float = BusSpec.WIDTH * 0.5 + 0.1
	const OVER_THE_KERB: float = 6.0
	var total: float = 0.0
	for spot: SweptPath.Spot in track.spots:
		var missing: Vector2 = _bed.missing_room(spot.place(), spot.right(), HALF_BODY)
		total += missing.x + missing.y
		if spot.is_axle:
			var short: float = absf(_bed.to_road(spot.place(), spot.right(), _WHEEL_ROOM))
			total += short + maxf(short - _RESERVE, 0.0) * OVER_THE_KERB
	return total


## Streckt Bögen, die enger sind, als der Bus lenken kann. Dabei holt die Linie davor und danach
## weiter aus.
func _relax() -> bool:
	const PASSES: int = 40
	const REACH: int = 14
	const SOFTNESS: float = 0.6
	const EVENLY: int = 4
	var bends: PackedInt32Array = []
	for number: int in range(maxi(_first, 1), mini(_last, _lane.points.size() - 2) + 1):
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
