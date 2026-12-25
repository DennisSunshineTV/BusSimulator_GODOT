class_name Boarding
extends RefCounted
## Einstieg an der vorderen Tür: Schlange, Kasse und Verteilung auf die Plätze.

## Der Bus ist voll; dieser Fahrgast bleibt zurück.
signal refused(passenger: Passenger)
## Ein Fahrschein wird gedruckt oder geprüft.
signal paid(is_cash: bool)

const _QUEUE_PACE: float = 0.8
## Zeigen von Karte oder Telefon geht schneller als Bezahlen.
const _SHOW_SPEED: float = 1.45
const _CHANGE_SECONDS: float = 1.1

var _cabin: Cabin
var _area: WaitingArea
var _queue: Array[Passenger] = []
var _next: Passenger
var _payer: Passenger
var _payments: int = 0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


static func create(cabin: Cabin) -> Boarding:
	var boarding: Boarding = Boarding.new()
	boarding._cabin = cabin
	boarding._random.seed = 71
	return boarding


## Niemand steht mehr an oder an der Kasse.
func is_done() -> bool:
	return _queue.is_empty() and _next == null and _payer == null


## Stellt neue Fahrgäste an, die nächsten zuerst.
func call_up(passengers: Array[Passenger], area: WaitingArea) -> void:
	_area = area
	var door: Vector3 = _cabin.door_place(0)
	passengers.sort_custom(func(a: Passenger, b: Passenger) -> bool:
		return a.person.position.distance_squared_to(door) < b.person.position.distance_squared_to(door)
	)
	for passenger: Passenger in passengers:
		passenger.stage = Passenger.Stage.QUEUING
		passenger.slot = -1
		passenger.pause = 0.15 + _random.randf() * 0.7 + 0.22 * _queue.size()
		if passenger.spot != null and passenger.spot.is_bench:
			passenger.person.play(PersonClips.STAND_UP, 0.2)
			passenger.pause = 1.4
		_queue.append(passenger)


## Der Bus fährt ab: Wer noch draußen steht, wartet weiter.
func dismiss() -> void:
	for passenger: Passenger in _queue:
		passenger.stage = Passenger.Stage.WAITING
		passenger.spot = null
	_queue.clear()


func update(is_door_free: bool) -> void:
	for index: int in _queue.size():
		var passenger: Passenger = _queue[index]
		if passenger.pause <= 0.0 and passenger.slot != index:
			_move_up(passenger, index)
	if _payer != null:
		_serve()
	if _next != null and _payer == null and _next.walker.has_arrived():
		_payer = _next
		_next = null
		_go_to_desk(_payer, [_cabin.map.pay_point()])
	if not _queue.is_empty() and is_door_free and _has_room() and _cabin.is_open(0):
		var first: Passenger = _queue[0]
		if first.slot == 0 and first.pause <= 0.0 and first.walker.has_arrived():
			_let_in(first)


func _move_up(passenger: Passenger, index: int) -> void:
	var door: Vector3 = _cabin.door_place(0)
	var goal: Vector3 = _area.queue_point(door, _cabin.out(0), index)
	var way: PackedVector3Array = [goal]
	if passenger.slot < 0:
		way = _area.way_to(passenger.person.position, goal)
	passenger.slot = index
	passenger.walker.go(
		[Walker.Leg.new(_cabin.outside, way, passenger.person.model.clips.walk_speed * _QUEUE_PACE)],
		_area.queue_yaw(goal, door)
	)


func _let_in(passenger: Passenger) -> void:
	var free: CabinMap.Place = _cabin.map.find_place(passenger.rider, passenger.person.model.shape, _random)
	_queue.erase(passenger)
	for waiting: Passenger in _queue:
		waiting.pause = maxf(waiting.pause, 0.2 + _random.randf() * 0.35)
	if free == null:
		passenger.stage = Passenger.Stage.WAITING
		refused.emit(passenger)
		return
	passenger.reserve(free)
	passenger.rider.state = Rider.State.BOARDING
	passenger.stage = Passenger.Stage.ENTERING
	var map: CabinMap = _cabin.map
	if _payer == null and _next == null:
		_payer = passenger
		_go_to_desk(passenger, [map.sill(0), map.pay_point()])
	else:
		_next = passenger
		_go_to_desk(passenger, [map.sill(0), map.next_point()])


func _go_to_desk(passenger: Passenger, points: PackedVector3Array) -> void:
	_payments = 0
	passenger.walker.go([_cabin.leg(0, points, passenger.speed_on_stairs())], CabinMap.pay_yaw())


## Ob noch jemand eintreten kann: an die Kasse oder auf den Platz dahinter.
func _has_room() -> bool:
	return _next == null and (_payer == null or _cabin.map.has_next_point())


func _serve() -> void:
	var person: Person = _payer.person
	if _payer.stage == Passenger.Stage.ENTERING:
		if _payer.walker.has_arrived():
			_payer.stage = Passenger.Stage.PAYING
			_pay(person)
		return
	if not person.is_done() or _payer.pause > 0.0:
		return
	var wanted: int = 2 if _payer.rider.ticket == Rider.Ticket.CASH else 1
	if _payments < wanted:
		_pay(person)
		return
	_payer.go_to_place()
	_payer = null


func _pay(person: Person) -> void:
	_payments += 1
	var is_cash: bool = _payer.rider.ticket == Rider.Ticket.CASH
	paid.emit(is_cash)
	person.play(PersonClips.PAY, 0.2, 1.0 if is_cash else _SHOW_SPEED)
	_payer.pause = 2.4 + _CHANGE_SECONDS if is_cash and _payments == 1 else 0.0
