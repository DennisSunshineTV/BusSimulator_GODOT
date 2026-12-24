class_name LineDuty
extends Node3D
## Liniendienst während der Fahrt: verbindet Fahrplan, Fahrgäste, Uhr und Anzeigen im Bus.

signal notice(text: String)
signal finished(report: TripReport)

## So früh vor der Abfahrt steht der Bus an der ersten Haltestelle.
const LEAD_MINUTES: float = 2.0
const _LIMIT_SECONDS: float = 0.5

var trip: Trip
var service: LineService
var passengers: Passengers

var _bus: Bus
var _world: WorldData
var _index: WorldIndex
var _stock: PeopleStock
var _limit_age: float = 0.0


static func create(bus: Bus, world: WorldData, index: WorldIndex) -> LineDuty:
	var duty: LineDuty = LineDuty.new()
	duty.name = "LineDuty"
	duty._bus = bus
	duty._world = world
	duty._index = index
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
	var demand: Demand = Demand.create(
		trip, _bus.spec.seats, Atmosphere.weather, hash("%s %d" % [trip.route.title(), trip.departure])
	)
	service = LineService.create(trip, _bus, demand)
	service.notice.connect(notice.emit)
	service.finished.connect(finished.emit)
	add_child(service)
	passengers = Passengers.create(service, _world, _index, _stock)
	passengers.notice.connect(notice.emit)
	add_child(passengers)


## Mast der ersten Haltestelle.
func first_stop() -> BusStop:
	return _world.bus_stops[trip.route.stops[0].number]


func is_ready() -> bool:
	return passengers.is_ready()


func _exit_tree() -> void:
	Atmosphere.is_real_time = false


func _physics_process(delta: float) -> void:
	_limit_age += delta
	if service == null or _limit_age < _LIMIT_SECONDS:
		return
	_limit_age = 0.0
	if not service.is_off_route():
		service.speed_limit = trip.route.limit_at(service.progress)
