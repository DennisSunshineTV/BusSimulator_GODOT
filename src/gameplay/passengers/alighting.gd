class_name Alighting
extends RefCounted
## Ausstieg: Wer sein Ziel erreicht, steht auf, wartet an einer Tür und geht über den Gehweg davon.

signal door_needed(door: int)

const _GAP_SECONDS: float = 0.85
## So lange wartet jemand vor einer geschlossenen Tür, bevor er eine andere nimmt.
const _PATIENCE: float = 5.0
## Vor dem Halt stehen die Ersten auf und drücken den Knopf.
const _RISE_DISTANCE: float = 150.0
const _MOST_EARLY: int = 2

var _cabin: Cabin
var _pauses: PackedFloat32Array = []
var _patience: Dictionary[Passenger, float] = {}


static func create(cabin: Cabin) -> Alighting:
	var alighting: Alighting = Alighting.new()
	alighting._cabin = cabin
	alighting._pauses.resize(cabin.bus.spec.doors.size())
	return alighting


## Vor dem Halt: Wer nicht bis zum Stillstand sitzen bleibt, geht schon zur Tür.
func prepare(leavers: Array[Passenger], distance: float) -> void:
	if leavers.is_empty() or distance > _RISE_DISTANCE or _cabin.map.is_coach():
		return
	var early: int = leavers.filter(func(passenger: Passenger) -> bool:
		return passenger.stage != Passenger.Stage.RIDING
	).size()
	for passenger: Passenger in leavers:
		if early >= _MOST_EARLY:
			return
		if passenger.stage != Passenger.Stage.RIDING or not _is_hasty(passenger):
			continue
		var door: int = _cabin.exit_door(passenger.place.section, passenger.place.point.z)
		var stand: Vector3 = _free_stand(door, leavers)
		if not stand.is_finite():
			continue
		early += 1
		if not _cabin.bus.equipment.is_stop_wanted and early == 1:
			passenger.will_press = true
			stand = _cabin.map.press_point(door, passenger.person.model.shape.height)
		passenger.get_up(door, stand)


static func _is_hasty(passenger: Passenger) -> bool:
	var shape: PersonShape = passenger.person.model.shape
	return PersonClips.holds_strap(shape) and shape.age != PersonShape.Age.SENIOR and passenger.rider.number % 4 != 0


func _free_stand(door: int, leavers: Array[Passenger]) -> Vector3:
	var taken: int = leavers.filter(func(passenger: Passenger) -> bool:
		return passenger.door == door and passenger.stage != Passenger.Stage.RIDING
	).size()
	var stands: PackedVector3Array = _cabin.map.door_stands(door)
	return stands[taken] if taken < stands.size() else Vector3.INF


## Am Halt: alle aufstehen lassen und nacheinander durch die Türen schicken.
func update(leavers: Array[Passenger], area: WaitingArea, delta: float) -> void:
	for door: int in _pauses.size():
		_pauses[door] -= delta
	var order: int = 0
	for passenger: Passenger in leavers:
		match passenger.stage:
			Passenger.Stage.RIDING:
				order += 1
				if passenger.pause <= 0.0 and passenger.door < 0:
					passenger.pause = 0.2 + order * 0.55
					passenger.door = _cabin.exit_door(passenger.place.section, passenger.place.point.z)
				elif passenger.pause <= 0.0:
					passenger.get_up(_cabin.exit_door(passenger.place.section, passenger.place.point.z))
			Passenger.Stage.AT_DOOR:
				_wait_at_door(passenger, area, delta)


func _wait_at_door(passenger: Passenger, area: WaitingArea, delta: float) -> void:
	var door: int = passenger.door
	if _cabin.is_open(door):
		if _pauses[door] <= 0.0:
			_pauses[door] = _GAP_SECONDS
			_patience.erase(passenger)
			passenger.step_out(_way_home(passenger, area))
		return
	var waited: float = _patience.get(passenger, 0.0) + delta
	_patience[passenger] = waited
	if waited < _PATIENCE:
		return
	_patience[passenger] = 0.0
	var other: int = _cabin.exit_door(_cabin.map.section_of(_cabin.bus.spec.doors[door].station), _cabin.bus.spec.doors[door].station)
	if other != door and _cabin.is_open(other):
		passenger.change_door(other)
	else:
		door_needed.emit(door)


func _way_home(passenger: Passenger, area: WaitingArea) -> PackedVector3Array:
	var outside: Vector3 = area.ground(_cabin.outside_door(passenger.door))
	var way: PackedVector3Array = [outside]
	var goes_ahead: bool = passenger.rider.number % 5 < (2 if passenger.door > 0 else 3)
	way.append_array(area.way_home(outside, goes_ahead))
	return way


## Ob jemand diese Tür gerade zum Aussteigen braucht.
static func uses_door(leavers: Array[Passenger], door: int) -> bool:
	return leavers.any(func(passenger: Passenger) -> bool:
		return passenger.door == door and passenger.stage in [
			Passenger.Stage.RISING, Passenger.Stage.TO_DOOR, Passenger.Stage.AT_DOOR, Passenger.Stage.LEAVING
		]
	)
