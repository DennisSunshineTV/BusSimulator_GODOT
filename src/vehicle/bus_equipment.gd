class_name BusEquipment
extends RefCounted
## Bordausrüstung: Türen, Blinker, Licht, Absenkung und Anzeigen.
##
## Der [Bus] schreibt die Zeit fort, Modell und Anzeigen lesen nur.

signal notice(text: String)
## Jemand hat den Haltewunschknopf gedrückt.
signal stop_requested

enum Indicator { OFF, LEFT, RIGHT, HAZARD }

const _DOOR_SECONDS: float = 2.0
const _PLUG_SECONDS: float = 3.2
const _BLINK_SECONDS: float = 0.68
const _KNEEL_SECONDS: float = 2.6
## Bis zu diesem Tempo geben die Türen frei.
const _DOOR_SPEED_KMH: float = 3.0
## Lenkeinschlag, nach dessen Rücknahme der Blinker ausgeht.
const _CANCEL_ANGLE: float = 0.16

## Öffnung je Tür von 0 bis 1 und der Sollzustand.
var door_opening: PackedFloat32Array = []
var door_wanted: Array[bool] = []
var indicator: Indicator = Indicator.OFF
var low_beam: bool = false
var cabin_light: bool = false
## Licht schaltet sich nach Dämmerung und Sicht, bis der Fahrer selbst eingreift.
var is_light_automatic: bool = true
var wipers: WiperDrive = WiperDrive.new()
var kneel_wanted: bool = false
## Absenkung von 0 bis 1.
var kneel: float = 0.0
var line: String = ""
var destination: String = ""
## Fahrt nach Fahrplan oder [code]null[/code] ohne Liniendienst.
var route_info: RouteInfo
## Haltewunsch, bis die Türen öffnen.
var is_stop_wanted: bool = false
## Lichtschranke je Tür: Solange jemand in der Tür steht, schließt sie nicht.
var door_blocked: Array[bool] = []

var _spec: BusSpec
var _blink: float = 0.0
var _has_turned: bool = false


func _init(spec: BusSpec) -> void:
	_spec = spec
	door_opening.resize(spec.doors.size())
	door_wanted.resize(spec.doors.size())
	door_wanted.fill(false)
	door_blocked.resize(spec.doors.size())
	door_blocked.fill(false)


func update(delta: float, speed_kmh: float, steer_angle: float) -> void:
	var seconds: float = (
		_PLUG_SECONDS if _spec.door_style == BusSpec.DoorStyle.PLUG else _DOOR_SECONDS
	)
	for index: int in door_opening.size():
		if door_blocked[index] and not door_wanted[index] and door_opening[index] > 0.0:
			door_wanted[index] = true
			notice.emit("Tür %d blockiert" % (index + 1))
		if door_opening[index] > 0.5:
			is_stop_wanted = false
		door_opening[index] = move_toward(
			door_opening[index], 1.0 if door_wanted[index] else 0.0, delta / seconds
		)
	if speed_kmh > _DOOR_SPEED_KMH:
		kneel_wanted = false
	kneel = move_toward(kneel, 1.0 if kneel_wanted else 0.0, delta / _KNEEL_SECONDS)
	_update_indicator(delta, steer_angle)


## Blinker läuft im Takt und stellt sich nach der Kurve selbst zurück.
func _update_indicator(delta: float, steer_angle: float) -> void:
	if indicator == Indicator.OFF:
		_blink = 0.0
		_has_turned = false
		return
	_blink = fposmod(_blink + delta / _BLINK_SECONDS, 1.0)
	if indicator == Indicator.HAZARD:
		return
	var turned: float = steer_angle if indicator == Indicator.RIGHT else -steer_angle
	if turned > _CANCEL_ANGLE:
		_has_turned = true
	elif _has_turned and turned < _CANCEL_ANGLE * 0.35:
		indicator = Indicator.OFF


func is_left_lit() -> bool:
	return _blink < 0.5 and indicator in [Indicator.LEFT, Indicator.HAZARD]


func is_right_lit() -> bool:
	return _blink < 0.5 and indicator in [Indicator.RIGHT, Indicator.HAZARD]


func toggle_indicator(which: Indicator) -> void:
	indicator = Indicator.OFF if indicator == which else which
	_blink = 0.0
	_has_turned = false


func are_doors_closed() -> bool:
	for opening: float in door_opening:
		if opening > 0.0:
			return false
	return not (true in door_wanted)


## Öffnet oder schließt eine Tür; während der Fahrt bleibt sie verriegelt.
func toggle_door(index: int, speed_kmh: float) -> void:
	if index < 0 or index >= door_wanted.size():
		return
	set_door(index, not door_wanted[index], speed_kmh)


func toggle_all_doors(speed_kmh: float) -> void:
	var open: bool = not (true in door_wanted)
	for index: int in door_wanted.size():
		set_door(index, open, speed_kmh)


func set_door(index: int, open: bool, speed_kmh: float) -> void:
	if open and speed_kmh > _DOOR_SPEED_KMH:
		notice.emit("Türen erst im Stand freigegeben")
		return
	door_wanted[index] = open


func toggle_kneeling(speed_kmh: float) -> void:
	if not kneel_wanted and speed_kmh > _DOOR_SPEED_KMH:
		notice.emit("Absenken nur im Stand")
		return
	kneel_wanted = not kneel_wanted


func request_stop() -> void:
	if not is_stop_wanted:
		is_stop_wanted = true
		stop_requested.emit()


func show_route(p_line: String, p_destination: String) -> void:
	line = p_line
	destination = p_destination


## Lichtautomatik; [param is_dim] verlangt Abblendlicht, [param is_dark] auch Innenlicht.
func follow_daylight(is_dim: bool, is_dark: bool) -> void:
	if is_light_automatic:
		low_beam = is_dim
		cabin_light = is_dark


func toggle_low_beam() -> void:
	is_light_automatic = false
	low_beam = not low_beam


func toggle_cabin_light() -> void:
	is_light_automatic = false
	cabin_light = not cabin_light


func cycle_wipers() -> void:
	notice.emit("Scheibenwischer: %s" % wipers.cycle())


## Stellt alles auf Abfahrt nach dem Versetzen des Busses.
func reset() -> void:
	door_opening.fill(0.0)
	door_wanted.fill(false)
	door_blocked.fill(false)
	is_stop_wanted = false
	indicator = Indicator.OFF
	kneel_wanted = false
	kneel = 0.0
	wipers.reset()
