class_name StandingRoom
extends RefCounted
## Legt die Stehplätze eines Busses an: zuerst an freien Wänden, dann unter den Schlaufen davor,
## zuletzt im Gang. Wie ungern man irgendwo steht, sagt [member CabinMap.Place.dislike].

const _LEFT_YAW: float = PI * 0.5
const _RIGHT_YAW: float = -PI * 0.5
## Breite eines Stehenden an der Wand und seine Lage quer im Bus.
const _WALL_WIDTH: float = 0.43
const _WALL_X: float = 0.92
const _WALL_DISLIKE: float = 6.0
const _FRONT_DISLIKE: float = 8.0
## Im Gang: locker verteilt, mit den Lücken dazwischen, dicht gedrängt.
const _AISLE_DISLIKES: PackedFloat32Array = [14.0, 22.0, 34.0]

var _spec: BusSpec
var _seats: SeatPlan
var _places: Array[CabinMap.Place] = []


static func create(spec: BusSpec, seats: SeatPlan) -> Array[CabinMap.Place]:
	var room: StandingRoom = StandingRoom.new()
	room._spec = spec
	room._seats = seats
	for section: int in spec.segments.size():
		for side: float in [-1.0, 1.0] as Array[float]:
			for wall: Vector2 in room._free_walls(section, side):
				room._stand_at_wall(section, side, wall)
		room._stand_in_aisle(section)
	return room._places


## Stehplatz auf Bodenhöhe so, dass die rechte Hand eine Schlaufe erreicht.
static func below_strap(spec: BusSpec, strap: Vector3, yaw: float) -> Vector3:
	var reach: Vector3 = Basis(Vector3.UP, yaw) * PersonClips.HOLD_STRAP
	return Vector3(strap.x - reach.x, spec.floor_height, strap.z - reach.z)


## Eine Reihe an der Wand, davor eine zweite unter den Schlaufen.
func _stand_at_wall(section: int, side: float, wall: Vector2) -> void:
	const FRONT_ROOM: float = 0.16
	const IN_THE_WAY: float = 0.4
	var yaw: float = _RIGHT_YAW if side < 0.0 else _LEFT_YAW
	# In der Mehrzweckfläche beginnt die Wand erst hinter der Lehne für Rollstuhlfahrende.
	var rest: float = _spec.doors[1].station - InteriorFittings.BACKREST_REACH
	var from: float = rest if side < 0.0 and rest > wall.x and rest < wall.y else wall.x
	var count: int = floori((wall.y - from) / _WALL_WIDTH)
	var row: Array[CabinMap.Place] = []
	for number: int in count:
		var station: float = lerpf(from, wall.y, (number + 0.5) / count)
		row.append(_add(section, Vector3(side * _WALL_X, _spec.floor_height, station), yaw, _WALL_DISLIKE))
	for strap: float in InteriorMesher.strap_stations(_spec, section):
		var grip: Vector3 = Vector3(side * InteriorMesher.RAIL_X, 0.0, strap)
		var station: float = below_strap(_spec, grip, yaw).z
		if station - FRONT_ROOM < wall.x or station + FRONT_ROOM > wall.y:
			continue
		var front: CabinMap.Place = _add_below_strap(section, grip, yaw, _FRONT_DISLIKE)
		for place: CabinMap.Place in row:
			if absf(place.point.z - station) < IN_THE_WAY and place.beside == null and front.window == null:
				place.beside = front
				front.window = place


## Im Gang erst an jeder zweiten Schlaufe mit Blick nach vorn, dann in den Lücken mit Blick nach
## hinten. Ist auch das besetzt, rücken alle zusammen: zwei unter jeder Schlaufe.
func _stand_in_aisle(section: int) -> void:
	var number: int = 0
	for strap: float in InteriorMesher.strap_stations(_spec, section):
		if _is_at_door(strap):
			continue
		number += 1
		var is_gap: bool = number % 2 == 1
		for faces_back: bool in [false, true] as Array[bool]:
			var side: float = -1.0 if faces_back else 1.0
			var level: int = 2 if faces_back != is_gap else 1 if is_gap else 0
			_add_below_strap(
				section, Vector3(side * InteriorMesher.RAIL_X, 0.0, strap), PI if faces_back else 0.0,
				_AISLE_DISLIKES[level]
			)


## Wandstücke zwischen Sitzen, Podesten und Türen, an denen mindestens einer stehen kann.
func _free_walls(section: int, side: float) -> Array[Vector2]:
	const KNEES: float = 0.56
	const BACKREST: float = 0.3
	const DOOR_ROOM: float = 0.14
	var span: Vector2 = InteriorMesher.rail_span(_spec, section)
	var blocked: Array[Vector2] = [Vector2(span.y, INF)]
	for seat: SeatPlan.Seat in _seats.in_section(section):
		if signf(seat.place.x) == side:
			blocked.append(Vector2(seat.place.z - KNEES, seat.place.z + BACKREST))
	for riser: SeatPlan.Riser in _seats.risers:
		if riser.section == section and riser.side == side:
			blocked.append(Vector2(riser.from, riser.to))
	for door: BusSpec.Door in _spec.doors:
		if side > 0.0 and _spec.segment_of(door.station) == section:
			var reach: float = door.width * 0.5 + DOOR_ROOM
			blocked.append(Vector2(door.station - reach, door.station + reach))
	blocked.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var result: Array[Vector2] = []
	var from: float = span.x
	for gap: Vector2 in blocked:
		if minf(gap.x, span.y) - from >= _WALL_WIDTH:
			result.append(Vector2(from, minf(gap.x, span.y)))
		from = maxf(from, gap.y)
	return result


func _is_at_door(station: float) -> bool:
	return _spec.doors.any(func(door: BusSpec.Door) -> bool: return absf(door.station - station) < 0.9)


func _add(section: int, point: Vector3, yaw: float, dislike: float) -> CabinMap.Place:
	var place: CabinMap.Place = CabinMap.Place.new()
	place.section = section
	place.point = point
	place.yaw = yaw
	place.dislike = dislike
	_places.append(place)
	return place


func _add_below_strap(section: int, strap: Vector3, yaw: float, dislike: float) -> CabinMap.Place:
	var place: CabinMap.Place = _add(section, below_strap(_spec, strap, yaw), yaw, dislike)
	place.has_strap = true
	return place
