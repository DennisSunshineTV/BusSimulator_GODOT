class_name Passengers
extends Node3D
## Alle sichtbaren Fahrgäste einer Fahrt: lässt sie rechtzeitig entstehen, führt Ein- und
## Ausstieg am Halt und räumt auf, wer aus dem Blick ist.

signal notice(text: String)
signal paid(is_cash: bool)

## Ausgestiegene verschwinden erst, wenn sie weit weg oder außer Sicht sind.
const _GONE_DISTANCE: float = 130.0
const _UNSEEN_DISTANCE: float = 45.0
## Vor dem Halt meldet sich der erste Aussteigende.
const _REQUEST_DISTANCE: float = 260.0
const _DOORWAY: float = 0.62
## Gewicht eines Fahrgasts mit Gepäck in kg.
const _WEIGHT: float = 75.0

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
	passengers._boarding.paid.connect(passengers.paid.emit)
	passengers._alighting.door_needed.connect(passengers._on_door_needed)
	passengers._random.seed = service.trip.departure
	service.stop_left.connect(passengers._on_stop_left)
	service.stop_passed.connect(passengers._on_stop_passed)
	passengers._expect(service.demand.riders.filter(
		func(rider: Rider) -> bool: return rider.from == Rider.ABOARD
	))
	passengers._plan_stop(0)
	return passengers


## Wer mitfährt, hängt im Szenenbaum am Bus und bliebe dort sonst als starre Figur sitzen.
func _exit_tree() -> void:
	for passenger: Passenger in _list:
		if is_instance_valid(passenger.person):
			passenger.remove()
	_list.clear()
	var loads: PackedFloat32Array = []
	loads.resize(cabin.bus.sections.size())
	cabin.bus.set_payload(loads)
	cabin.bus.equipment.door_blocked.fill(false)


## Alle für den Beginn der Fahrt stehen an ihrem Platz.
func is_ready() -> bool:
	return _expected.is_empty()


func everyone() -> Array[Passenger]:
	return _list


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
	_weigh()
	var camera: Camera3D = get_viewport().get_camera_3d()
	var acceleration: Vector2 = _service.monitor.acceleration
	var walkers: Array[Passenger] = AisleManners.walkers_in(_list)
	for index: int in range(_list.size() - 1, -1, -1):
		var passenger: Passenger = _list[index]
		passenger.give_way(AisleManners.is_blocked(passenger, _list), delta)
		passenger.update(delta)
		passenger.sway(acceleration)
		passenger.step_aside(AisleManners.sidestep(passenger, _list, walkers), delta)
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
	_service.is_exchange_done = leavers.is_empty() and _boarding.is_done() and not _is_expecting(next)


## Ob an einem Halt noch jemand fehlt, weil sein Mensch erst entsteht. Auf langsamen Rechnern führe
## der Bus ihm sonst davon.
func _is_expecting(stop: int) -> bool:
	return _expected.any(func(rider: Rider) -> bool: return rider.from == stop)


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


## Auch wenn der Bus an einem Halt vorbeifährt, entstehen am nächsten die Wartenden.
func _on_stop_passed(index: int, _was_missed: bool) -> void:
	_on_stop_left(index)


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


## Ein voller Bus fährt träger als ein leerer.
func _weigh() -> void:
	var loads: PackedFloat32Array = []
	loads.resize(_service.bus.sections.size())
	for passenger: Passenger in _list:
		if passenger.is_aboard():
			loads[passenger.current_section()] += _WEIGHT
	_service.bus.set_payload(loads)


func _is_over(passenger: Passenger, distance: float, is_seen: bool) -> bool:
	var is_left: bool = passenger.stage == Passenger.Stage.WAITING and passenger.rider.state == Rider.State.LEFT_BEHIND
	if passenger.stage != Passenger.Stage.AWAY and not is_left:
		return false
	return distance > _GONE_DISTANCE or (distance > _UNSEEN_DISTANCE and not is_seen)
