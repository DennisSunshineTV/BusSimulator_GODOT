class_name LineService
extends Node
## Dienst auf einer Linie: verfolgt den Bus von Halt zu Halt, vergleicht mit dem Fahrplan und
## schreibt die Auswertung.

## Türen offen an einem Halt; Fahrgäste dürfen ein- und aussteigen.
signal stop_reached(index: int)
signal stop_left(index: int)
signal stop_passed(index: int, was_missed: bool)
signal finished(report: TripReport)
signal notice(text: String)

enum Phase { AT_STOP, DRIVING, FINISHED }

const _TICK_SECONDS: float = 0.1
## So weit darf die vordere Tür vor oder hinter dem Haltepunkt stehen.
const STOP_REACH: float = 9.0
const _MOST_GAP: float = 3.2
## Ab dieser Strecke hinter dem Haltepunkt gilt der Halt als durchfahren.
const _PASSED: float = 16.0
const _OFF_ROUTE: float = 30.0

var trip: Trip
var route: LineRoute
var demand: Demand
var report: TripReport
var monitor: RideMonitor = RideMonitor.new()
var bus: Bus
var phase: Phase = Phase.AT_STOP
## Der Halt, an dem der Bus steht oder zu dem er fährt.
var next: int = 0
## Strecke der vorderen Tür entlang der Linie.
var progress: float = 0.0
## Abstand der vorderen Tür von der Linie.
var offset: float = 0.0
## Ob alle Fahrgäste an diesem Halt fertig sind; die Fahrgäste schreiben es.
var is_exchange_done: bool = true
## Tempolimit an der aktuellen Stelle in km/h.
var speed_limit: float = 50.0

var _age: float = 0.0
## Kilometerstand zu Beginn der Fahrt, in Metern.
var _started_at: float = 0.0


static func create(p_trip: Trip, p_bus: Bus, p_demand: Demand) -> LineService:
	var service: LineService = LineService.new()
	service.name = "LineService"
	service.trip = p_trip
	service.route = p_trip.route
	service.bus = p_bus
	service.demand = p_demand
	service.report = TripReport.create(p_trip)
	service.report.events = service.monitor.counts
	service.monitor.event.connect(service._on_ride_event)
	service.progress = p_trip.route.stops[0].distance
	service._started_at = p_bus.odometer
	return service


## Spielzeit in Minuten nach Mitternacht.
static func now() -> float:
	return Atmosphere.hours * 60.0


## Verspätung in Minuten; negativ, wenn der Bus zu früh ist.
func delay() -> float:
	var planned: float = float(trip.planned(next)) if phase == Phase.AT_STOP else trip.planned_at(progress)
	# Fahrten über Mitternacht zählen weiter.
	return wrapf(now() - planned, -720.0, 720.0)


func next_stop() -> LineStop:
	return route.stops[next]


func distance_to_stop() -> float:
	return route.stops[next].distance - progress


func is_off_route() -> bool:
	return offset > _OFF_ROUTE


## Ob am nächsten Halt jemand ein- oder aussteigen will.
func is_stop_needed() -> bool:
	return trip.is_last(next) or not demand.waiting_at(next).is_empty() or not demand.leaving_at(next).is_empty()


## Außenkante der vorderen Tür.
func front_door() -> Vector3:
	var section: BusSection = bus.sections[0]
	return section.global_transform * Vector3(
		BusSpec.WIDTH * 0.5, 0.0, section.local_z(bus.spec.doors[0].station)
	)


func _physics_process(delta: float) -> void:
	if phase == Phase.FINISHED or bus.is_frozen():
		monitor.reset()
		return
	monitor.update(bus, speed_limit, delta)
	report.distance_km = (bus.odometer - _started_at) * 0.001
	_age += delta
	if _age < _TICK_SECONDS:
		return
	_age = 0.0
	_locate()
	if phase == Phase.AT_STOP:
		_wait_at_stop()
	else:
		_approach_stop()


func _locate() -> void:
	const BACK: float = 20.0
	const AHEAD: float = 60.0
	var door: Vector3 = front_door()
	var place: Vector2 = Vector2(door.x, door.z)
	var from: float = maxf(progress - BACK, 0.0)
	var to: float = minf(progress + AHEAD, route.length())
	if is_off_route():
		# Nach einem Umweg darf es überall bis kurz hinter den nächsten Halt weitergehen.
		from = 0.0 if next == 0 else route.stops[next - 1].distance
		to = minf(route.stops[next].distance + AHEAD, route.length())
	progress = route.locate(place, from, to)
	var closest: Vector3 = route.point_at(progress)
	offset = place.distance_to(Vector2(closest.x, closest.z))


## Lage der vorderen Tür zum Haltepunkt: x nach vorn, y Spalt zum Bordstein.
func door_position(index: int) -> Vector2:
	var stop: LineStop = route.stops[index]
	var door: Vector3 = front_door()
	var ahead: Vector2 = route.heading_at(stop.distance)
	var away: Vector2 = Vector2(stop.kerb.x - door.x, stop.kerb.z - door.z)
	return Vector2(-away.dot(ahead), away.dot(Vector2(-ahead.y, ahead.x)))


## Ob der Bus so steht, dass an diesem Halt ein- und ausgestiegen werden kann.
func is_standing_at(index: int) -> bool:
	const STANDING_KMH: float = 0.6
	if bus.speed_kmh() > STANDING_KMH:
		return false
	var place: Vector2 = door_position(index)
	return absf(place.x) < STOP_REACH and absf(place.y) < _MOST_GAP


func _approach_stop() -> void:
	if is_standing_at(next) and not bus.equipment.are_doors_closed():
		phase = Phase.AT_STOP
		_record_arrival()
		return
	if progress > route.stops[next].distance + _PASSED and not is_off_route():
		_pass_stop()


func _record_arrival() -> void:
	var record: TripReport.StopRecord = report.records[next]
	var place: Vector2 = door_position(next)
	record.along = place.x
	record.gap = place.y
	record.actual = now()
	is_exchange_done = false
	stop_reached.emit(next)


func _wait_at_stop() -> void:
	const MOVED: float = 4.0
	var record: TripReport.StopRecord = report.records[next]
	if not record.was_served() and not bus.equipment.are_doors_closed() and is_standing_at(next):
		_record_arrival()
	if trip.is_last(next):
		if record.was_served() and is_exchange_done:
			_count_exchange(next)
			_finish()
		return
	if bus.equipment.are_doors_closed() and progress > route.stops[next].distance + record_offset() + MOVED:
		record.actual = now()
		if not record.was_served():
			record.was_missed = is_stop_needed()
			_leave_behind(next)
		_count_exchange(next)
		phase = Phase.DRIVING
		stop_left.emit(next)
		next += 1


func _count_exchange(index: int) -> void:
	var record: TripReport.StopRecord = report.records[index]
	for rider: Rider in demand.riders:
		if rider.from == index and rider.state not in [Rider.State.WAITING, Rider.State.LEFT_BEHIND]:
			record.boarded += 1
		if rider.to == index and rider.state in [Rider.State.LEAVING, Rider.State.GONE]:
			record.alighted += 1


## Wo der Bus an diesem Halt stand, relativ zum Haltepunkt.
func record_offset() -> float:
	var record: TripReport.StopRecord = report.records[next]
	return record.along if record.was_served() else 0.0


func _pass_stop() -> void:
	var record: TripReport.StopRecord = report.records[next]
	record.was_missed = is_stop_needed()
	record.actual = now()
	_leave_behind(next)
	stop_passed.emit(next, record.was_missed)
	if trip.is_last(next):
		_finish()
		return
	next += 1


## Wer mitfahren wollte, bleibt stehen; wer aussteigen wollte, muss bis zum nächsten Halt.
func _leave_behind(index: int) -> void:
	for rider: Rider in demand.waiting_at(index):
		rider.state = Rider.State.LEFT_BEHIND
	for rider: Rider in demand.leaving_at(index):
		rider.to = index + 1


func _finish() -> void:
	phase = Phase.FINISHED
	report.passengers = demand.riders.filter(func(rider: Rider) -> bool:
		return rider.state not in [Rider.State.WAITING, Rider.State.LEFT_BEHIND]
	).size()
	finished.emit(report)


func _on_ride_event(kind: RideMonitor.Kind) -> void:
	const TEXTS: Dictionary[RideMonitor.Kind, String] = {
		RideMonitor.Kind.HARD_BRAKE: "Zu stark gebremst",
		RideMonitor.Kind.HARD_START: "Zu ruckartig angefahren",
		RideMonitor.Kind.FAST_CORNER: "Zu schnell durch die Kurve",
		RideMonitor.Kind.SPEEDING: "Tempolimit überschritten",
	}
	if kind == RideMonitor.Kind.SPEEDING or demand.aboard() > 0:
		notice.emit(TEXTS[kind])
