class_name Passenger
extends RefCounted
## Ein Fahrgast in der Szene: führt aus, was ihm Einstieg und Ausstieg auftragen.

enum Stage {
	WAITING, QUEUING, ENTERING, PAYING, GOING_IN, SITTING_DOWN, RIDING, RISING, TO_DOOR, AT_DOOR, LEAVING, AWAY
}

## Gehtempo im Verhältnis zum zügigen Gehen.
const _INSIDE_PACE: float = 0.68
const _ROW_SPEED: float = 0.5
const _STAIR_SPEED: float = 0.55
## Grad Neigung je m/s² Beschleunigung, sitzend und stehend.
const _SWAY: Vector2 = Vector2(1.3, 2.6)
const _MOST_SWAY: float = 7.0
## So lange lässt er anderen den Vortritt; danach drängt er sich vorbei.
const _PATIENCE: float = 1.4
const _SQUEEZE_SECONDS: float = 2.5
## Meter je Sekunde beim Ausweichen im Gang.
const _SIDESTEP_SPEED: float = 0.55

var rider: Rider
var person: Person
var walker: Walker
var stage: Stage = Stage.WAITING
var place: CabinMap.Place
var spot: WaitingArea.Spot
var door: int = -1
## Platz in der Schlange, zu dem er zuletzt gegangen ist.
var slot: int = -1
## Sekunden, bis er sich wieder rührt.
var pause: float = 0.0
## Drückt vor der Tür noch den Haltewunschknopf.
var will_press: bool = false

var _cabin: Cabin
var _stand: Vector3
var _held: float = 0.0
var _squeeze: float = 0.0


static func create(p_rider: Rider, model: PersonModel, cabin: Cabin) -> Passenger:
	var passenger: Passenger = Passenger.new()
	passenger.rider = p_rider
	passenger.person = Person.create(model)
	passenger.walker = Walker.new(passenger.person)
	passenger._cabin = cabin
	return passenger


func speed_inside() -> float:
	return person.model.clips.walk_speed * _INSIDE_PACE


func speed_on_stairs() -> float:
	return _STAIR_SPEED if _cabin.map.is_coach() else speed_inside()


## Sitzt oder steht von Anfang an auf seinem Platz.
func start_riding(p_place: CabinMap.Place) -> void:
	_take(p_place)
	var point: Vector3 = place.point
	if place.is_seat:
		point = _cabin.map.seat_feet(place, person.model.rig)
	_cabin.put(person, place.section, point, place.yaw)
	_settle()


func _take(p_place: CabinMap.Place) -> void:
	place = p_place
	place.rider = rider


## Geht vom Zahltisch zu einem reservierten Platz.
func go_to_place() -> void:
	stage = Stage.GOING_IN
	var rig: PersonRig = person.model.rig
	var legs: Array[Walker.Leg] = _cabin.legs(_cabin.map.way_to_place(place, rig), speed_inside())
	if _cabin.map.is_coach():
		legs[0].speed = _STAIR_SPEED
	if place.is_seat:
		legs.append(_cabin.leg(place.section, _cabin.map.way_into_row(place, rig), _ROW_SPEED, 0.0))
	else:
		legs.append(_cabin.leg(place.section, [place.point], _ROW_SPEED))
	walker.go(legs, place.yaw)


func reserve(p_place: CabinMap.Place) -> void:
	_take(p_place)


## Steht auf und geht zu einer Tür; [param stand] ist ein Wartepunkt unter einer Schlaufe.
func get_up(p_door: int, stand: Vector3 = Vector3.INF) -> void:
	door = p_door
	_stand = stand
	stage = Stage.RISING
	if place.is_seat:
		person.play(PersonClips.STAND_UP, 0.2)


func _walk_to_door() -> void:
	stage = Stage.TO_DOOR
	var map: CabinMap = _cabin.map
	var rig: PersonRig = person.model.rig
	var legs: Array[Walker.Leg] = []
	var station: float = map.aisle_point(place, rig).z
	if place.is_seat:
		var way: PackedVector3Array = map.way_into_row(place, rig)
		way.reverse()
		legs.append(_cabin.leg(place.section, way, _ROW_SPEED, 0.0))
	var ways: Array[CabinMap.Stretch] = (
		map.way_to_stand(place.section, station, door, _stand) if _stand.is_finite()
		else map.way_to_door(place.section, station, door)
	)
	legs.append_array(_cabin.legs(ways, speed_inside()))
	place.rider = null
	place = null
	walker.go(legs, CabinMap.door_yaw())


## Geht im Bus weiter zu einer anderen Tür, wenn seine geschlossen bleibt.
func change_door(other: int) -> void:
	var map: CabinMap = _cabin.map
	var from: Vector3 = _stand
	if not from.is_finite():
		from = Vector3(0.0, map.spec.floor_height, map.spec.doors[door].station)
	var section: int = map.section_of(map.spec.doors[door].station)
	door = other
	_stand = Vector3.INF
	stage = Stage.TO_DOOR
	walker.go(_cabin.legs(map.way_to_door(section, from.z, other), speed_inside()), CabinMap.door_yaw())


## Steigt durch seine Tür aus und geht über [param way] davon.
func step_out(way: PackedVector3Array) -> void:
	stage = Stage.LEAVING
	var map: CabinMap = _cabin.map
	var entry: BusSpec.Door = _cabin.bus.spec.doors[door]
	var section: int = map.section_of(entry.station)
	var inner: Vector3 = Vector3(0.5, map.spec.floor_height, entry.station)
	var points: PackedVector3Array = [map.sill(door)] if map.is_coach() else [inner, map.sill(door)]
	walker.go([
		_cabin.leg(section, points, speed_on_stairs()),
		Walker.Leg.new(_cabin.outside, way, person.model.clips.walk_speed),
	])


## Schreibt die eigenen Schritte fort; Warten an Tür und Kasse regeln Einstieg und Ausstieg.
func update(delta: float) -> void:
	pause = maxf(pause - delta, 0.0)
	walker.step(delta)
	person.is_inside = person.get_parent() != _cabin.outside
	match stage:
		Stage.GOING_IN:
			if walker.has_arrived():
				if place.is_seat:
					stage = Stage.SITTING_DOWN
					person.play(PersonClips.SIT_DOWN, 0.2)
				else:
					_settle()
		Stage.SITTING_DOWN:
			if person.is_done():
				_settle()
		Stage.RISING:
			if not place.is_seat or person.is_done():
				_walk_to_door()
		Stage.TO_DOOR:
			if walker.has_arrived():
				stage = Stage.AT_DOOR
				if will_press:
					person.play(PersonClips.PRESS, 0.2)
				elif _stand.is_finite():
					person.play(PersonClips.HOLD, 0.35)
		Stage.AT_DOOR:
			if will_press and person.is_done():
				will_press = false
				_cabin.bus.equipment.request_stop()
				_go_under_strap()
		Stage.LEAVING:
			if not person.is_inside:
				stage = Stage.AWAY
				rider.state = Rider.State.GONE


## Nach dem Knopfdruck einen Schritt weiter an die nächste Schlaufe.
func _go_under_strap() -> void:
	var stands: PackedVector3Array = _cabin.map.door_stands(door)
	if stands.is_empty():
		person.play(PersonClips.IDLE)
		return
	_stand = stands[-1]
	stage = Stage.TO_DOOR
	var section: int = _cabin.map.section_of(_stand.z)
	walker.go([_cabin.leg(section, [_stand], _ROW_SPEED, CabinMap.door_yaw())], CabinMap.door_yaw())


func _settle() -> void:
	stage = Stage.RIDING
	rider.state = Rider.State.RIDING
	var can_hold: bool = place.has_strap and PersonClips.holds_strap(person.model.shape)
	person.play(PersonClips.SIT if place.is_seat else PersonClips.HOLD if can_hold else PersonClips.IDLE, 0.3)


## Bleibt stehen, solange jemand im Weg ist, aber nicht endlos.
func give_way(is_blocked: bool, delta: float) -> void:
	_squeeze = maxf(_squeeze - delta, 0.0)
	_held = _held + delta if is_blocked else 0.0
	if _held > _PATIENCE:
		_held = 0.0
		_squeeze = _SQUEEZE_SECONDS
	walker.is_held = is_blocked and _squeeze <= 0.0


## Lehnt sich gegen die Beschleunigung; [param acceleration] zählt nach rechts und nach vorn.
func sway(acceleration: Vector2) -> void:
	var is_seated: bool = place != null and place.is_seat and stage == Stage.RIDING
	var push: Vector2 = -acceleration.rotated(-person.rotation.y) * (_SWAY.x if is_seated else _SWAY.y)
	push = push.limit_length(_MOST_SWAY)
	person.lean = Vector2(push.y, push.x) if person.is_inside else Vector2.ZERO


## Tritt im Gang zur Seite, damit ein anderer vorbeikommt.
func step_aside(wanted: float, delta: float) -> void:
	person.sidestep = move_toward(person.sidestep, wanted, _SIDESTEP_SPEED * delta)


## Wagenteil, in dem er sich aufhält.
func current_section() -> int:
	if place != null:
		return place.section
	return _cabin.map.section_of(_cabin.map.spec.doors[maxi(door, 0)].station)


func is_aboard() -> bool:
	return stage >= Stage.ENTERING and stage <= Stage.LEAVING


func remove() -> void:
	if place != null:
		place.rider = null
	person.queue_free()
