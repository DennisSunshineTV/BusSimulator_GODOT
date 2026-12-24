class_name WaitingArea
extends RefCounted
## Wo Fahrgäste an einer Haltestelle warten, anstehen und nach dem Aussteigen weggehen.


class Spot:
	extends RefCounted
	var point: Vector3
	var yaw: float
	## Sitzt auf der Bank; [member point] liegt dann unter der Hüfte.
	var is_bench: bool = false


const _LEAST_GAP: float = 0.72
const _MAST_GAP: float = 0.5
const _QUEUE_GAP: float = 0.62
## Abstand der Wartenden von der Buswand.
const _BESIDE_BUS: float = 0.62
const _AWAY_STEP: float = 1.6
const _MOST_AWAY: float = 55.0

var platform: StopPlatform
var _index: WorldIndex
var _spots: Array[Spot] = []
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


static func create(p_platform: StopPlatform, index: WorldIndex, p_seed: int) -> WaitingArea:
	var area: WaitingArea = WaitingArea.new()
	area.platform = p_platform
	area._index = index
	area._random.seed = p_seed
	return area


## Sucht einen freien Platz; Ältere bekommen die Bank, bei Regen drängen alle unters Dach.
func take_spot(shape: PersonShape, is_raining: bool) -> Spot:
	var wants_bench: bool = _random.randf() < (0.9 if shape.age == PersonShape.Age.SENIOR else 0.3)
	if wants_bench:
		var seat: Spot = _find_bench()
		if seat != null:
			_spots.append(seat)
			return seat
	const TRIES: int = 40
	var best: Spot = null
	var widest: float = -INF
	for attempt: int in TRIES:
		var is_under_roof: bool = platform.has_shelter and _random.randf() < (0.95 if is_raining else 0.3)
		var spot: Spot = _draw_shelter() if is_under_roof else _draw_kerbside(attempt)
		var gap: float = _room(spot.point)
		if gap > widest:
			widest = gap
			best = spot
		if gap > _LEAST_GAP:
			break
	_spots.append(best)
	return best


func _room(point: Vector3) -> float:
	var room: float = platform.place_at(0.0, platform.mast_offset()).distance_to(point) - _MAST_GAP + _LEAST_GAP
	room = minf(room, _bin().distance_to(point) - 0.4 + _LEAST_GAP)
	for other: Spot in _spots:
		room = minf(room, other.point.distance_to(point))
	return room


func _bin() -> Vector3:
	if platform.has_shelter:
		return platform.place_at(-StopPlatform.SHELTER_BEHIND + StopPlatform.SHELTER_LENGTH * 0.5 + 0.45, platform.width)
	return platform.place_at(-1.0, platform.width - 0.25)


func _find_bench() -> Spot:
	var stop: BusStop = platform.stop
	var along: float = -StopPlatform.SHELTER_BEHIND
	var beyond: float = platform.width + StopPlatform.SHELTER_DEPTH - 0.52
	var places: PackedFloat32Array = [-0.95, 0.35, 0.95, -0.3]
	if not platform.has_shelter:
		if not (stop.bench or stop.shelter):
			return null
		along = -2.6
		beyond = platform.width - 0.5
		places = [-0.45, 0.4]
	for offset: float in places:
		var point: Vector3 = _at(along, along + offset, beyond)
		if platform.has_shelter:
			point.y = platform.place_at(along, platform.width).y + 0.02
		if _spots.any(func(spot: Spot) -> bool: return spot.point.distance_to(point) < 0.5):
			continue
		var seat: Spot = Spot.new()
		seat.point = point
		seat.yaw = Walker.yaw_of(-platform.outward_at(along))
		seat.is_bench = true
		return seat
	return null


## Bank und Halle stehen gerade; ihre Achsen gelten an der Stelle [param origin].
func _at(origin: float, along: float, beyond: float) -> Vector3:
	return (
		platform.place_at(origin, platform.width) + platform.ahead_at(origin) * (along - origin)
		+ platform.outward_at(origin) * (beyond - platform.width)
	)


func _draw_shelter() -> Spot:
	var along: float = -StopPlatform.SHELTER_BEHIND
	var spot: Spot = Spot.new()
	spot.point = _at(along, along + _random.randf_range(-1.75, 1.6), platform.width + _random.randf_range(0.12, 0.42))
	spot.point.y = platform.place_at(along, platform.width).y + 0.02
	spot.yaw = Walker.yaw_of(-platform.outward_at(along)) + _random.randfn(0.0, 0.4)
	return spot


## Am Bordstein rund um den Mast; mit jedem Fehlversuch weiter nach hinten.
func _draw_kerbside(attempt: int) -> Spot:
	var spot: Spot = Spot.new()
	var along: float = _random.randf_range(-3.5 - attempt * 0.2, 0.6)
	if platform.side > 0.0:
		along = maxf(along, platform.from - platform.distance)
	else:
		along = maxf(along, platform.distance - platform.to)
	spot.point = platform.place_at(along, _random.randf_range(0.55, maxf(platform.width - 0.3, 0.6)))
	# Die meisten blicken zur Straße, viele dem Bus entgegen.
	var toward: Vector3 = -platform.outward_at(along) - platform.ahead_at(along) * _random.randf_range(-0.2, 1.3)
	spot.yaw = Walker.yaw_of(toward) + _random.randfn(0.0, 0.25)
	return spot


## Platz in der Schlange vor der vorderen Tür. [param door] ist deren Mitte an der Buswand.
func queue_point(door: Vector3, out: Vector3, number: int) -> Vector3:
	var back: Vector3 = Vector3(-out.z, 0.0, out.x)
	var point: Vector3 = door + out * _BESIDE_BUS
	if number > 0:
		point += back * (0.35 + number * _QUEUE_GAP) + out * (0.12 if number % 2 == 0 else -0.06)
	return ground(point)


## Blick eines Wartenden in der Schlange: zur Tür.
func queue_yaw(point: Vector3, door: Vector3) -> float:
	return Walker.yaw_of(door - point)


func ground(point: Vector3) -> Vector3:
	return Vector3(point.x, _index.standing_height(Vector2(point.x, point.z)), point.z)


## Weg von einem Warteplatz zu einem Punkt am Bus, um Mast und Halle herum.
func way_to(from: Vector3, goal: Vector3) -> PackedVector3Array:
	var way: PackedVector3Array = []
	var here: Vector2 = _along_beyond(from)
	var there: Vector2 = _along_beyond(goal)
	var lane: float = minf(platform.width - 0.25, platform.mast_offset() - 0.48)
	if here.y > platform.width - 0.1:
		# Zuerst aus der Halle heraus.
		way.append(platform.place_at(here.x, maxf(lane, 0.45)))
	var mast: Vector2 = Vector2(0.0, platform.mast_offset())
	if Geometry2D.get_closest_point_to_segment(mast, here, there).distance_to(mast) < _MAST_GAP:
		way.append(platform.place_at(signf(here.x) * 0.35, maxf(lane, 0.35)))
	way.append(goal)
	return way


## Lage eines Punkts gegenüber dem Mast: nach vorn und hinter dem Bordstein.
func _along_beyond(point: Vector3) -> Vector2:
	var mast: Vector3 = platform.place_at(0.0, 0.0)
	var away: Vector3 = point - mast
	return Vector2(away.dot(platform.ahead_at(0.0)), away.dot(platform.outward_at(0.0)))


## Weg über den Gehweg davon, vor oder hinter dem Bus. Endet mit der Straße.
func way_home(from: Vector3, goes_ahead: bool) -> PackedVector3Array:
	var start: float = _along_beyond(from).x
	var room_ahead: float = platform.geometry.length() - platform.distance if platform.side > 0.0 else platform.distance
	var room_behind: float = platform.geometry.length() - room_ahead
	var lane: float = clampf(platform.width * 0.5, 0.5, 0.85)
	if absf(lane - platform.mast_offset()) < _MAST_GAP:
		lane = maxf(platform.mast_offset() - _MAST_GAP, 0.4)
	if minf(room_ahead - start, start + room_behind) < 12.0:
		goes_ahead = room_ahead - start > start + room_behind
	var reach: float = minf((room_ahead - start if goes_ahead else start + room_behind) - 2.0, _MOST_AWAY)
	var way: PackedVector3Array = []
	var steps: int = maxi(floori(reach / _AWAY_STEP), 1)
	for number: int in range(1, steps + 1):
		var along: float = start + number * _AWAY_STEP * (1.0 if goes_ahead else -1.0)
		var at: float = clampf(
			platform.distance + platform.side * along, 0.5, platform.geometry.length() - 0.5
		)
		var place: Vector3 = platform.geometry.sample(
			at, platform.side * (platform.geometry.half_at(at) + lane)
		)
		way.append(ground(place))
	return way
