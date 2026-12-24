class_name Passengers
extends Node3D
## Alle sichtbaren Fahrgäste einer Fahrt: lässt sie rechtzeitig entstehen, führt Ein- und
## Ausstieg am Halt und räumt auf, wer aus dem Blick ist.

signal notice(text: String)

## Ausgestiegene verschwinden erst, wenn sie weit weg oder außer Sicht sind.
const _GONE_DISTANCE: float = 130.0
const _UNSEEN_DISTANCE: float = 45.0
## Vor dem Halt meldet sich der erste Aussteigende.
const _REQUEST_DISTANCE: float = 260.0
const _DOORWAY: float = 0.62

var cabin: Cabin
var _service: LineService
var _world: WorldData
var _index: WorldIndex
var _stock: PeopleStock
var _boarding: Boarding
var _alighting: Alighting
var _list: Array[Passenger] = []
var _areas: Dictionary[int, WaitingArea] = {}
## Fahrgäste, deren Mensch noch entsteht.
var _expected: Array[Rider] = []
var _planned_stop: int = -1
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


static func create(service: LineService, world: WorldData, index: WorldIndex, stock: PeopleStock) -> Passengers:
	var passengers: Passengers = Passengers.new()
	passengers.name = "Passengers"
	passengers.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	passengers._service = service
	passengers._world = world
	passengers._index = index
	passengers._stock = stock
	passengers.cabin = Cabin.create(service.bus, passengers)
	passengers._boarding = Boarding.create(passengers.cabin)
	passengers._alighting = Alighting.create(passengers.cabin)
	passengers._boarding.refused.connect(passengers._on_refused)
	passengers._alighting.door_needed.connect(passengers._on_door_needed)
	passengers._random.seed = service.trip.departure
	service.stop_left.connect(passengers._on_stop_left)
	passengers._expect(service.demand.riders.filter(
		func(rider: Rider) -> bool: return rider.from == Rider.ABOARD
	))
	passengers._plan_stop(0)
	return passengers


## Alle für den Beginn der Fahrt stehen an ihrem Platz.
func is_ready() -> bool:
	return _expected.is_empty()


func count_boarding() -> int:
	return _list.filter(func(passenger: Passenger) -> bool:
		return passenger.stage in [Passenger.Stage.QUEUING, Passenger.Stage.ENTERING, Passenger.Stage.PAYING]
	).size()


func count_leaving() -> int:
	return _leavers().size()


## Lässt die Wartenden an einem Halt entstehen.
func _plan_stop(stop: int) -> void:
	_planned_stop = stop
	if stop >= _service.route.stops.size():
		return
	var mast: BusStop = _world.bus_stops[_service.route.stops[stop].number]
	var platform: StopPlatform = StopPlatform.create(mast, _index)
	if platform != null:
		_areas[stop] = WaitingArea.create(platform, _index, _service.trip.departure * 31 + stop)
	_expect(_service.demand.waiting_at(stop))


func _expect(riders: Array[Rider]) -> void:
	for rider: Rider in riders:
		_expected.append(rider)
		_stock.order(rider.number, 5.0 + _expected.size() * 0.01)


func _process(delta: float) -> void:
	_let_appear()
	if _service.phase != LineService.Phase.FINISHED:
		_run_stop(delta)
	_block_doors()
	var camera: Camera3D = get_viewport().get_camera_3d()
	var acceleration: Vector2 = _service.monitor.acceleration
	for index: int in range(_list.size() - 1, -1, -1):
		var passenger: Passenger = _list[index]
		passenger.give_way(_is_way_blocked(passenger), delta)
		passenger.update(delta)
		passenger.sway(acceleration)
		var distance: float = 0.0
		var is_seen: bool = true
		if camera != null:
			var head: Vector3 = passenger.person.global_position + Vector3.UP * 1.3
			distance = camera.global_position.distance_to(head)
			is_seen = distance < 1.5 or camera.is_position_in_frustum(head)
		if _is_over(passenger, distance, is_seen):
			passenger.remove()
			_list.remove_at(index)
			continue
		passenger.person.animate(delta, distance, is_seen)


## Höchstens einer je Bild, damit nichts ruckelt.
func _let_appear() -> void:
	for rider: Rider in _expected:
		var model: PersonModel = _stock.find(rider.number)
		if model == null:
			continue
		_expected.erase(rider)
		_appear(rider, model)
		return


func _appear(rider: Rider, model: PersonModel) -> void:
	var passenger: Passenger = Passenger.create(rider, model, cabin)
	_list.append(passenger)
	if rider.from == Rider.ABOARD:
		var place: CabinMap.Place = cabin.map.find_place(rider, model.shape, _random)
		if place == null:
			_list.erase(passenger)
			passenger.person.free()
			rider.state = Rider.State.GONE
			return
		passenger.start_riding(place)
		return
	add_child(passenger.person)
	var area: WaitingArea = _areas.get(rider.from)
	if area == null:
		passenger.person.position = _service.route.stops[rider.from].kerb
		return
	var spot: WaitingArea.Spot = area.take_spot(model.shape, Atmosphere.weather.rain > 0.15)
	passenger.spot = spot
	passenger.person.position = spot.point
	passenger.person.rotation.y = spot.yaw
	if spot.is_bench:
		var ahead: Vector3 = Basis(Vector3.UP, spot.yaw) * Vector3.FORWARD
		passenger.person.position += ahead * PersonClips.seat_reach(model.rig)
		passenger.person.play(PersonClips.SIT, 0.0)


func _run_stop(delta: float) -> void:
	var next: int = _service.next
	var leavers: Array[Passenger] = _leavers()
	if _service.phase == LineService.Phase.DRIVING and not _is_at_stop():
		if not leavers.is_empty() and _service.distance_to_stop() < _REQUEST_DISTANCE * _haste(leavers[0]):
			_alighting.prepare(leavers, _service.distance_to_stop())
			if not leavers.any(func(passenger: Passenger) -> bool: return passenger.will_press):
				_service.bus.equipment.request_stop()
		return
	if not _is_at_stop():
		return
	var area: WaitingArea = _areas.get(next)
	if area == null:
		_service.is_exchange_done = true
		return
	_alighting.update(leavers, area, delta)
	var waiting: Array[Passenger] = _list.filter(func(passenger: Passenger) -> bool:
		return (
			passenger.stage == Passenger.Stage.WAITING and passenger.rider.from == next
			and passenger.rider.state == Rider.State.WAITING
		)
	)
	if not waiting.is_empty():
		_boarding.call_up(waiting, area)
	_boarding.update(not Alighting.uses_door(leavers, 0))
	_service.is_exchange_done = leavers.is_empty() and _boarding.is_done()


## Manche melden sich früh, andere erst kurz vor dem Halt.
static func _haste(passenger: Passenger) -> float:
	return 0.7 + 0.1 * (passenger.rider.number % 7)


## Der Bus steht so am Halt, dass man einsteigen kann.
func _is_at_stop() -> bool:
	const REACH: float = 3.4
	if not cabin.is_standing():
		return false
	var place: Vector2 = _service.door_position(_service.next)
	return absf(place.x) < LineService.STOP_REACH and absf(place.y) < REACH


func _leavers() -> Array[Passenger]:
	return _list.filter(func(passenger: Passenger) -> bool:
		return passenger.rider.to == _service.next and passenger.is_aboard()
	)


func _on_stop_left(index: int) -> void:
	_boarding.dismiss()
	if index + 1 > _planned_stop:
		_plan_stop(index + 1)


func _on_refused(passenger: Passenger) -> void:
	passenger.rider.state = Rider.State.LEFT_BEHIND
	notice.emit("Der Bus ist voll")


func _on_door_needed(door: int) -> void:
	notice.emit("Fahrgäste warten an Tür %d" % (door + 1))


## Meldet der Lichtschranke jeder Tür, ob jemand auf der Schwelle steht.
func _block_doors() -> void:
	var equipment: BusEquipment = _service.bus.equipment
	for door: int in equipment.door_blocked.size():
		var place: Vector3 = cabin.door_place(door)
		equipment.door_blocked[door] = _list.any(func(passenger: Passenger) -> bool:
			if passenger.stage not in [Passenger.Stage.ENTERING, Passenger.Stage.LEAVING, Passenger.Stage.AWAY]:
				return false
			var away: Vector3 = passenger.person.global_position - place
			return Vector2(away.x, away.z).length() < _DOORWAY
		)


## Ob im Bus ein anderer dicht vor ihm steht. Wer später kam, wartet.
func _is_way_blocked(passenger: Passenger) -> bool:
	const GAP: float = 0.58
	if not passenger.walker.is_walking() or not passenger.person.is_inside:
		return false
	var heading: Vector3 = passenger.walker.heading()
	for other: Passenger in _list:
		if other == passenger or other.person.get_parent() != passenger.person.get_parent():
			continue
		if other.stage in [Passenger.Stage.RIDING, Passenger.Stage.SITTING_DOWN, Passenger.Stage.WAITING, Passenger.Stage.AWAY]:
			continue
		var away: Vector3 = other.person.position - passenger.person.position
		if away.length_squared() > GAP * GAP or away.dot(heading) < 0.2:
			continue
		var is_facing: bool = other.walker.is_walking() and away.dot(other.walker.heading()) < -0.2
		if not is_facing or _list.find(other) < _list.find(passenger):
			return true
	return false


func _is_over(passenger: Passenger, distance: float, is_seen: bool) -> bool:
	var is_left: bool = passenger.stage == Passenger.Stage.WAITING and passenger.rider.state == Rider.State.LEFT_BEHIND
	if passenger.stage != Passenger.Stage.AWAY and not is_left:
		return false
	return distance > _GONE_DISTANCE or (distance > _UNSEEN_DISTANCE and not is_seen)
