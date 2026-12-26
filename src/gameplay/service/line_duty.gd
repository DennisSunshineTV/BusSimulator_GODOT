class_name LineDuty
extends Node3D
## Liniendienst während der Fahrt: verbindet Fahrplan, Fahrgäste, Uhr und Anzeigen im Bus.

signal notice(text: String)
signal finished(report: TripReport)

## So früh vor der Abfahrt steht der Bus an der ersten Haltestelle.
const LEAD_MINUTES: float = 2.0
const _UPDATE_SECONDS: float = 0.5

var trip: Trip
var service: LineService
var passengers: Passengers
var announcer: Announcer
var cabin_sounds: CabinSounds

var _bus: Bus
var _world: WorldData
var _index: WorldIndex
var _stock: PeopleStock
var _age: float = 0.0


static func create(bus: Bus, world: WorldData, index: WorldIndex) -> LineDuty:
	var duty: LineDuty = LineDuty.new()
	duty.name = "LineDuty"
	duty._bus = bus
	duty._world = world
	duty._index = index
	duty.announcer = Announcer.create(bus)
	duty.add_child(duty.announcer)
	duty.cabin_sounds = CabinSounds.create(bus)
	duty.add_child(duty.cabin_sounds)
	return duty


## Beginnt eine Fahrt; der Bus muss danach an die erste Haltestelle gestellt werden.
func begin(p_trip: Trip) -> void:
	trip = p_trip
	if service != null:
		service.queue_free()
		passengers.queue_free()
	Atmosphere.is_real_time = true
	if not Atmosphere.is_time_fixed:
		Atmosphere.hours = fposmod(trip.departure - LEAD_MINUTES, 1440.0) / 60.0
	if _stock == null:
		_stock = PeopleStock.new(Atmosphere.temperature(), Atmosphere.day * 97 + trip.departure)
	var places: int = CabinMap.create(_bus.spec).places.size()
	var demand: Demand = Demand.create(trip, _bus.spec.seats, places, Atmosphere.weather)
	service = LineService.create(trip, _bus, demand)
	service.notice.connect(notice.emit)
	service.finished.connect(finished.emit)
	add_child(service)
	passengers = Passengers.create(service, _world, _index, _stock)
	passengers.notice.connect(notice.emit)
	add_child(passengers)
	announcer.follow(service)
	cabin_sounds.follow(passengers)
	_bus.equipment.route_info = RouteInfo.new()
	_update_info()


func is_ready() -> bool:
	return passengers.is_ready()


func _exit_tree() -> void:
	Atmosphere.is_real_time = false
	_bus.equipment.route_info = null


func _physics_process(delta: float) -> void:
	_age += delta
	if service == null or _age < _UPDATE_SECONDS:
		return
	_age = 0.0
	if not service.is_off_route():
		service.speed_limit = trip.route.limit_at(service.progress)
	_update_info()


## Versorgt Bordrechner und Fahrgastbildschirme.
func _update_info() -> void:
	var info: RouteInfo = _bus.equipment.route_info
	info.stops.clear()
	info.times.clear()
	for index: int in range(service.next, mini(service.next + RouteInfo.SHOWN, trip.route.stops.size())):
		info.stops.append(trip.route.stops[index].name)
		info.times.append(trip.planned_text(index))
	info.delay = service.delay()
	info.delay_text = Timetable.delay_text(info.delay)
	info.is_at_stop = service.phase != LineService.Phase.DRIVING
