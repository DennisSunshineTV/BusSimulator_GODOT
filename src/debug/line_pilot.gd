class_name LinePilot
extends RefCounted
## Fährt eine Linie wie ein Busfahrer: hält an den Haltestellen, öffnet die Türen, wartet auf
## die Fahrgäste und fährt weiter. Für Tests und Messfahrten.

const _DECELERATION: float = 0.8
const _LOOK_AHEAD: float = 260.0
const _LEAST_STAY: float = 2.5

var pilot: Autopilot
## Wartet an Haltestellen bis zur planmäßigen Abfahrt.
var keeps_schedule: bool = false

var _bus: Bus
var _service: LineService
var _stay: float = 0.0
var _is_leaving: bool = false


func _init(service: LineService) -> void:
	_service = service
	_bus = service.bus
	pilot = Autopilot.new(_bus, service.route.path)
	_bus.controls.parking_brake = true


## Einmal je Zehntelsekunde aufrufen.
func drive() -> void:
	const TICK: float = 0.1
	if _service.phase == LineService.Phase.FINISHED:
		_hold()
		return
	if _service.phase == LineService.Phase.AT_STOP and not _is_leaving:
		_serve(TICK)
		return
	if _service.phase == LineService.Phase.DRIVING:
		_is_leaving = false
	_stay = 0.0
	pilot.target_speed = _allowed_speed()
	pilot.stop_distance = _distance_to_halt()
	pilot.steer()
	if _bus.speed_kmh() < 0.4 and pilot.stop_distance < 0.8:
		_open_doors(true)
		_bus.controls.parking_brake = true


func _serve(delta: float) -> void:
	_stay += delta
	_hold()
	if _service.trip.is_last(_service.next) or not _service.report.records[_service.next].was_served():
		_open_doors(true)
		return
	var is_early: bool = keeps_schedule and _service.delay() < 0.0
	if _stay < _LEAST_STAY or not _service.is_exchange_done or is_early:
		return
	_open_doors(false)
	if _bus.equipment.are_doors_closed():
		_is_leaving = true
		_bus.controls.parking_brake = false
		_bus.controls.brake = 0.0


func _hold() -> void:
	_bus.controls.throttle = 0.0
	_bus.controls.brake = 0.5


func _open_doors(is_open: bool) -> void:
	for door: int in _bus.spec.doors.size():
		_bus.equipment.set_door(door, is_open, _bus.speed_kmh())


## Strecke, bis die vordere Tür am nächsten Haltepunkt steht; unendlich, wenn niemand will.
func _distance_to_halt() -> float:
	if _service.phase == LineService.Phase.AT_STOP or not _service.is_stop_needed():
		return INF
	return _service.distance_to_stop()


func _allowed_speed() -> float:
	const STEP: float = 10.0
	const SHARE: float = 0.96
	var route: LineRoute = _service.route
	var result: float = INF
	var ahead: float = 0.0
	while ahead < _LOOK_AHEAD:
		var limit: float = route.limit_at(minf(_service.progress + ahead, route.length())) / 3.6 * SHARE
		result = minf(result, sqrt(limit * limit + 2.0 * _DECELERATION * ahead))
		ahead += STEP
	return result
