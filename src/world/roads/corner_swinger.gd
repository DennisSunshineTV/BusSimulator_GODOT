class_name CornerSwinger
extends RefCounted
## Lässt eine Fahrlinie vor Ecken weiter ausholen oder zieht sie glatt, damit auch die hinteren
## Wagen der Gelenkbusse auf der Fahrbahn bleiben.

const _SHORT_BUSES: Array[BusSpec.Id] = [BusSpec.Id.SOLO, BusSpec.Id.COACH]
const _LONG_BUSES: Array[BusSpec.Id] = [BusSpec.Id.ARTICULATED, BusSpec.Id.DOUBLE_ARTICULATED]
## So viele Punkte vorher stehen alle Wagen eines Gelenkbusses auf der Linie.
const _RUN_UP: int = 20
## So viel muss eine andere Linie bringen.
const _WORTHWHILE: float = 0.1

var _bed: RoadBed
var _specs: Dictionary[BusSpec.Id, BusSpec] = {}
var _lane: LanePath
## Bereich der Linie, der gerade angepasst wird.
var _first: int
var _last: int
var _best: PackedVector3Array = []
var _least: float
## So viel Mühe dürfen die kurzen Busse höchstens haben.
var _allowed: float


func _init(lane: LanePath, bed: RoadBed) -> void:
	_lane = lane
	_bed = bed


func improve() -> void:
	for corner: Vector2i in _cut_corners():
		_swing_nearby(corner)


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


## Sucht nur im Umkreis einer Ecke; auf einer langen Linie dauerte sonst jeder Versuch zu lange.
func _swing_nearby(corner: Vector2i) -> void:
	const MARGIN: int = _RUN_UP * 3
	var whole: PackedVector3Array = _lane.points
	var from: int = maxi(corner.x - MARGIN, 0)
	_lane.points = whole.slice(from, corner.y + MARGIN + 1)
	_swing_wider(corner - Vector2i(from, from))
	for number: int in _lane.points.size():
		whole[from + number] = _lane.points[number]
	_lane.points = whole


## Lässt die Linie rund um eine Ecke weiter ausholen oder ersetzt ein Stück durch einen glatten Bogen.
## Von mehreren Versuchen bleibt der, der den Gelenkbussen am meisten hilft und den übrigen Bussen
## nicht schadet.
func _swing_wider(corner: Vector2i) -> void:
	const PLACES: Array[int] = [-8, -4, 0, 4]
	const REACHES: Array[int] = [5, 9]
	const AMOUNTS: Array[float] = [-0.8, -0.4, 0.4, 0.8]
	const SPANS: Array[int] = [4, 7, 11, 16]
	const ATTEMPTS: int = 6
	const HARMLESS: float = 0.05
	_first = maxi(corner.x - _RUN_UP, 1)
	_last = mini(corner.y + _RUN_UP, _lane.points.size() - 2)
	var middle: int = roundi((corner.x + corner.y) * 0.5)
	_allowed = _strain(_SHORT_BUSES) + HARMLESS
	_least = _strain(_LONG_BUSES)
	_best = _lane.points
	for _attempt: int in ATTEMPTS:
		if _least < _WORTHWHILE:
			break
		var start: PackedVector3Array = _best
		for place: int in PLACES:
			for reach: int in REACHES:
				for amount: float in AMOUNTS:
					_lane.points = start.duplicate()
					_lane.shift(_bow(middle + place, reach, amount))
					_compare()
		for before: int in SPANS:
			for after: int in SPANS:
				_lane.points = start.duplicate()
				_draw_arc(maxi(middle - before, _first), mini(middle + after, _last))
				_compare()
		if _best == start:
			break
	_lane.points = _best


## Merkt sich die Linie, wenn sie besser ist als die beste bisher.
func _compare() -> void:
	LaneFitter.relax(_lane, _first, _last)
	var strain: float = _strain(_LONG_BUSES, _least - _WORTHWHILE)
	if strain < _least - _WORTHWHILE and _strain(_SHORT_BUSES, _allowed) <= _allowed:
		_least = strain
		_best = _lane.points


## Verbindet zwei Punkte der Linie durch einen Bogen, der an beiden in ihrer Richtung verläuft.
func _draw_arc(from: int, to: int) -> void:
	var start: Vector3 = _lane.points[from]
	var end: Vector3 = _lane.points[to]
	var leaving: Vector2 = _lane.heading(from)
	var arriving: Vector2 = _lane.heading(to)
	var pull: float = LanePath.arc_pull(start.distance_to(end), absf(leaving.angle_to(arriving)))
	for number: int in range(from + 1, to):
		var share: float = (number - from) / float(to - from)
		var place: Vector3 = LanePath.arc_point(
			start, end, Vector3(leaving.x, 0.0, leaving.y) * pull, Vector3(arriving.x, 0.0, arriving.y) * pull, share
		)
		_lane.points[number] = Vector3(place.x, _lane.points[number].y, place.z)


## Versatz nach rechts, der rund um einen Punkt weich an- und abschwillt.
func _bow(middle: int, reach: int, amount: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = []
	result.resize(_lane.points.size())
	for number: int in range(maxi(middle - reach, _first), mini(middle + reach, _last) + 1):
		result[number] = amount * (0.5 + 0.5 * cos(PI * (number - middle) / reach))
	return result


## Wie weit diese Busse im Bereich insgesamt neben die Fahrbahn geraten, an Wände stoßen und
## enger lenken müssten, als sie können. Über [param limit] hört die Prüfung auf.
func _strain(buses: Array[BusSpec.Id], limit: float = INF) -> float:
	const SHARPNESS: float = 10.0
	var total: float = 0.0
	for which: BusSpec.Id in buses:
		var start: int = maxi(_first - _RUN_UP, 0)
		var track: SweptPath = _track(which, start)
		for number: int in range(start + 1, mini(_last + _RUN_UP, _lane.points.size() - 1)):
			track.advance(_lane.place(number))
			if number >= _first:
				total += _miss(track) + absf(LaneFitter.excess(_lane, number)) * SHARPNESS
				if total > limit:
					return total
	return total


func _track(which: BusSpec.Id, start: int) -> SweptPath:
	if not _specs.has(which):
		_specs[which] = BusSpec.create(which)
	return SweptPath.new(_specs[which], _lane.place(start), _lane.heading(start))


## Wie weit die Räder gerade neben der Fahrbahn stehen und wie viel Platz bis zur nächsten Wand fehlt.
## Zu wenig Reserve bis zum Bordstein zählt nur schwach, eine Berührung mit der Wand am stärksten.
func _miss(track: SweptPath) -> float:
	const HALF_BODY: float = BusSpec.WIDTH * 0.5 + 0.3
	const OVER_THE_KERB: float = 6.0
	const AGAINST_WALL: float = 20.0
	var total: float = 0.0
	for spot: SweptPath.Spot in track.spots:
		var missing: Vector2 = _bed.missing_room(spot.place(), spot.right(), HALF_BODY)
		total += (missing.x + missing.y) * AGAINST_WALL
		if spot.is_axle:
			var short: float = absf(_bed.to_road(spot.place(), spot.right(), LaneFitter.WHEEL_ROOM))
			total += short + maxf(short - LaneFitter.RESERVE, 0.0) * OVER_THE_KERB
	return total
