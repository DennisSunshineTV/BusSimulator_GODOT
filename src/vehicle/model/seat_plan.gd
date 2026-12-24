class_name SeatPlan
extends RefCounted
## Verteilt die Fahrgastsitze nach dem Grundriss des Busses. Die Plätze dienen dem
## Modell und später den Fahrgästen.


class Seat:
	extends RefCounted
	var section: int
	## Fußpunkt des Sitzes; x quer, y Höhe, z Station. Blick nach vorn.
	var place: Vector3
	## Sitz am Gang, mit Haltegriff.
	var is_aisle: bool


## Podest unter einer Sitzreihe.
class Riser:
	extends RefCounted
	var section: int
	var side: float
	## Innenkante; über dem Radkasten bleibt nur der Streifen am Gang.
	var outer_x: float
	var from: float
	var to: float
	var height: float


const _CITY_PITCH: float = 0.76
const _COACH_PITCH: float = 0.8
const _WINDOW_X: float = 0.955
const _AISLE_X: float = 0.5
const _ARCH_RISE: float = 0.34

var seats: Array[Seat] = []
var risers: Array[Riser] = []
var _spec: BusSpec


static func create(spec: BusSpec) -> SeatPlan:
	var plan: SeatPlan = SeatPlan.new()
	plan._spec = spec
	for index: int in spec.segments.size():
		for side: float in [-1.0, 1.0] as Array[float]:
			plan._fill_side(index, side)
	plan._add_back_row()
	return plan


func in_section(index: int) -> Array[Seat]:
	return seats.filter(func(seat: Seat) -> bool: return seat.section == index)


func _is_coach() -> bool:
	return _spec.id == BusSpec.Id.COACH


func _fill_side(index: int, side: float) -> void:
	var segment: BusSpec.Segment = _spec.segments[index]
	var is_last: bool = index == _spec.segments.size() - 1
	var station: float = segment.front + 0.75
	if index == 0:
		station = 3.35 if _is_coach() else 2.75
	var end: float = segment.back - (1.4 if is_last else 0.4)
	while station < end:
		var blocked_until: float = _blocked_until(index, side, station)
		if blocked_until > 0.0:
			station = blocked_until + 0.5
			continue
		var arch: BusSpec.Axle = null if _is_coach() else _arch_near(segment, station)
		var height: float = _spec.floor_height
		if arch != null:
			# Auf dem Radkasten passt genau eine Reihe.
			station = maxf(station, arch.station)
			height += _ARCH_RISE
			var wheel_box: float = _spec.wheel_radius + BodyPlan.ARCH_GAP
			var front: float = arch.station - wheel_box - 0.32
			if index == 0:
				front = maxf(front, 2.12)
			_add_riser(index, side, front, arch.station - wheel_box, _ARCH_RISE, 1.2)
			_add_riser(index, side, arch.station - wheel_box, station + 0.42, _ARCH_RISE, 0.55)
		_add_pair(index, side, station, height)
		station += _COACH_PITCH if _is_coach() else _CITY_PITCH
		if arch != null:
			station = maxf(station, arch.station + 1.15)


## Ende des Türbereichs, in dem [param station] liegt, sonst 0. Gegenüber der zweiten Tür
## bleibt die Mehrzweckfläche frei.
func _blocked_until(index: int, side: float, station: float) -> float:
	for number: int in _spec.doors.size():
		var door: BusSpec.Door = _spec.doors[number]
		if _spec.segment_of(door.station) != index:
			continue
		var reach: float = door.width * 0.5 + 0.1
		if side < 0.0:
			if number != 1 or _is_coach():
				continue
			reach = 0.75
		if station + 0.3 > door.station - reach and station - 0.5 < door.station + reach:
			return door.station + reach
	return 0.0


func _arch_near(segment: BusSpec.Segment, station: float) -> BusSpec.Axle:
	for axle: BusSpec.Axle in segment.axles:
		if absf(axle.station - station) < 0.95:
			return axle
	return null


func _add_back_row() -> void:
	var index: int = _spec.segments.size() - 1
	var station: float = _spec.length - 0.62
	var rise: float = 0.0 if _is_coach() else 0.3
	if rise > 0.0:
		for side: float in [-1.0, 1.0] as Array[float]:
			_add_riser(index, side, station - 0.6, _spec.length - 0.23, rise, 1.2)
	_add_pair(index, -1.0, station, _spec.floor_height + rise)
	_add_pair(index, 1.0, station, _spec.floor_height + rise)
	_add_seat(index, Vector3(0.0, _spec.floor_height + rise, station), false)


func _add_pair(index: int, side: float, station: float, height: float) -> void:
	_add_seat(index, Vector3(side * _WINDOW_X, height, station), false)
	_add_seat(index, Vector3(side * _AISLE_X, height, station), true)


func _add_seat(index: int, place: Vector3, is_aisle: bool) -> void:
	var seat: Seat = Seat.new()
	seat.section = index
	seat.place = place
	seat.is_aisle = is_aisle
	seats.append(seat)


func _add_riser(
	index: int, side: float, from: float, to: float, height: float, outer_x: float
) -> void:
	var riser: Riser = Riser.new()
	riser.section = index
	riser.side = side
	riser.outer_x = outer_x
	riser.from = from
	riser.to = to
	riser.height = height
	risers.append(riser)
