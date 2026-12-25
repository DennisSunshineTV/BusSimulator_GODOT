class_name Powertrain
extends RefCounted
## Motor und Getriebe. Liefert aus Pedalstellung und Raddrehzahl das Radmoment.

enum Selector { REVERSE = -1, NEUTRAL = 0, DRIVE = 1 }

const IDLE_RPM: float = 550.0
const _MAX_RPM: float = 2300.0
const _STALL_RPM: float = 1350.0
const _SHIFT_SECONDS: float = 0.45
const _HOLD_SECONDS: float = 1.1
const _EFFICIENCY: float = 0.92
const _REVERSE_RATIO: float = 4.2
const _REVERSE_TOP_SPEED: float = 4.2
## Die Elektronik begrenzt die Anfahrbeschleunigung, damit Stehende Halt finden.
const _COMFORT_ACCELERATION: float = 1.45
## Und sie lässt die Zugkraft weich ansteigen, in m/s³.
const _COMFORT_JERK: float = 2.4
const _TO_RPM: float = 60.0 / TAU
## Bergab ohne Fahrpedal hält das Getriebe den Gang, damit der Motor bremst: ab diesem Gefälle
## (Sinus) etwas, ab dem zweiten ganz.
const _DOWNHILL: Vector2 = Vector2(-0.02, -0.05)
## Hochgeschaltet wird dann erst hier, zurück, solange der tiefere Gang darunter bleibt.
const _HOLD_RPM: float = 2050.0
const _DROP_RPM: float = 1750.0
## Stärkste Verzögerung der Dauerbremse und das Tempo in m/s, ab dem sie arbeitet.
const _RETARDER_DECELERATION: float = 1.2
const _RETARDER_SPEED: float = 4.0
## Verbrauch von Leerlauf und Nebenaggregaten in kW, bezogen auf den Vorrat.
const _DIESEL_BASE: float = 18.0
const _ELECTRIC_BASE: float = 7.0
const _DIESEL_YIELD: float = 0.4
const _ELECTRIC_YIELD: float = 0.88

var selector: Selector = Selector.NEUTRAL
var gear: int = 1
var rpm: float = IDLE_RPM
## Abgerufene Leistung von -1 (Rückgewinnung) bis 1, für die Anzeige.
var load_share: float = 0.0
## Vorrat an Kraftstoff oder Ladung von 0 bis 1.
var energy: float = 0.92
## Masse des Busses mit Fahrgästen in kg.
var mass: float
## Wirkung der Dauerbremse von 0 bis 1.
var retarder: float = 0.0

var _spec: BusSpec
var _throttle: float = 0.0
var _shift_left: float = 0.0
var _since_shift: float = 0.0
## Derzeit freigegebene Beschleunigung in m/s².
var _pull: float = 0.0
## Tempo, das die Dauerbremse bergab hält.
var _coasting_speed: float = 0.0


func _init(spec: BusSpec) -> void:
	_spec = spec
	mass = spec.total_mass()


func is_electric() -> bool:
	return _spec.drive == BusSpec.Drive.ELECTRIC


func gear_label() -> String:
	match selector:
		Selector.REVERSE:
			return "R"
		Selector.NEUTRAL:
			return "N"
	return "D" if is_electric() else "D%d" % gear


## Gesamtes Antriebsmoment aller Räder in Nm. [param wheel_speed] in rad/s, vorwärts
## positiv; [param grade] ist die Steigung in Fahrtrichtung (Sinus).
func update(
	throttle: float, wheel_speed: float, grade: float, is_held: bool, delta: float
) -> float:
	_throttle = move_toward(_throttle, throttle, delta * (3.0 if throttle > _throttle else 6.0))
	if selector == Selector.NEUTRAL:
		_shift_left = 0.0
		gear = 1
		rpm = lerpf(rpm, IDLE_RPM + _throttle * (_MAX_RPM - IDLE_RPM), 1.0 - exp(-4.0 * delta))
		load_share = 0.0
		_use_energy(delta)
		return 0.0
	var direction: float = float(selector)
	var speed: float = wheel_speed * direction * _spec.wheel_radius
	var top_speed: float = (
		_spec.top_speed_kmh / 3.6 if selector == Selector.DRIVE else _REVERSE_TOP_SPEED
	)
	var torque: float = (
		_electric_torque(speed) if is_electric()
		else _diesel_torque(wheel_speed * direction, grade * direction, is_held, delta)
	)
	torque -= _retarder_torque(speed, grade * direction)
	torque = _soften(torque, grade * direction, delta)
	if torque > 0.0:
		torque *= clampf(top_speed - speed, 0.0, 1.0)
	_use_energy(delta)
	return torque * direction


## Begrenzt Beschleunigung und Ruck. Was der Hang bremst oder schiebt, gleicht das Moment sofort
## aus.
func _soften(torque: float, climb: float, delta: float) -> float:
	var unit: float = mass * _spec.wheel_radius
	var slope: float = 9.81 * climb
	if torque <= 0.0:
		_pull = 0.0
		return torque
	_pull = clampf(torque / unit - slope, 0.0, minf(_pull + _COMFORT_JERK * delta, _COMFORT_ACCELERATION))
	return clampf(unit * (_pull + slope), 0.0, torque)


## Zehrt vom Vorrat; Rekuperation lädt den Akku wieder auf.
func _use_energy(delta: float) -> void:
	var power: float = load_share * _spec.power_kw
	if is_electric():
		power = _ELECTRIC_BASE + (power / _ELECTRIC_YIELD if power > 0.0 else power * _ELECTRIC_YIELD)
	else:
		power = _DIESEL_BASE + maxf(power, 0.0) / _DIESEL_YIELD
	energy = clampf(energy - power * delta / 3600.0 / _spec.energy_kwh, 0.0, 1.0)


## Dauerbremse: Bergab hält sie das Tempo, bei dem der Fahrer vom Fahrpedal gegangen ist.
func _retarder_torque(speed: float, climb: float) -> float:
	retarder = 0.0
	if not _spec.has_retarder or _throttle > 0.02:
		_coasting_speed = speed
		return 0.0
	_coasting_speed = minf(_coasting_speed, speed)
	if climb > _DOWNHILL.x or speed < _RETARDER_SPEED:
		return 0.0
	retarder = clampf((speed - _coasting_speed) * 1.5, 0.0, 1.0)
	return retarder * _RETARDER_DECELERATION * mass * _spec.wheel_radius


func _diesel_torque(wheel_speed: float, climb: float, is_held: bool, delta: float) -> float:
	_since_shift += delta
	_shift_left = maxf(0.0, _shift_left - delta)
	var ratio: float = _ratio()
	var geared: float = maxf(0.0, wheel_speed) * ratio * _TO_RPM
	if selector == Selector.DRIVE:
		_choose_gear(geared, climb)
		ratio = _ratio()
		geared = maxf(0.0, wheel_speed) * ratio * _TO_RPM
	# Im ersten Gang arbeitet der Wandler, darüber ist er überbrückt.
	var slipping: bool = gear == 1 or selector == Selector.REVERSE
	var free: float = IDLE_RPM + (_throttle * (_STALL_RPM - IDLE_RPM) if slipping else 0.0)
	var target: float = clampf(maxf(geared, free), IDLE_RPM, _MAX_RPM)
	rpm = lerpf(rpm, target, 1.0 - exp(-9.0 * delta))
	var speed_ratio: float = clampf(geared / target, 0.0, 1.0)
	var gain: float = lerpf(1.9, 1.0, clampf(speed_ratio / 0.85, 0.0, 1.0)) if slipping else 1.0
	var engine: float = _throttle * torque_at(rpm) * _spec.peak_torque
	var drag: float = 0.0
	if _throttle < 0.05 and geared > IDLE_RPM * 1.1:
		drag = _spec.peak_torque * lerpf(0.05, 0.14, clampf(geared / _MAX_RPM, 0.0, 1.0))
	# Kriechen im Leerlauf; bei getretener Bremse trennt das Getriebe.
	if _throttle < 0.05 and slipping and not is_held:
		engine = maxf(engine, _spec.peak_torque * 0.07 * (1.0 - speed_ratio))
	load_share = _throttle * torque_at(rpm)
	var link: float = 1.0 - clampf(_shift_left / _SHIFT_SECONDS * 2.0, 0.0, 1.0)
	return (engine * gain - drag) * ratio * _EFFICIENCY * link


func _ratio() -> float:
	if selector == Selector.REVERSE:
		return _REVERSE_RATIO * _spec.final_drive
	return _spec.gears[gear - 1] * _spec.final_drive


func _choose_gear(geared: float, climb: float) -> void:
	if _since_shift < _HOLD_SECONDS:
		return
	var holding: float = 0.0 if _throttle > 0.05 else smoothstep(_DOWNHILL.x, _DOWNHILL.y, climb)
	var up: float = lerpf(lerpf(1150.0, 1900.0, _throttle), _HOLD_RPM, holding)
	var down: float = lerpf(720.0, 1050.0, _throttle)
	var before: int = gear
	if geared > up and gear < _spec.gears.size():
		gear += 1
	elif gear > 1:
		var lower: float = geared * _spec.gears[gear - 2] / _spec.gears[gear - 1]
		if geared < down or lower < _DROP_RPM * holding:
			gear -= 1
	if gear != before:
		_since_shift = 0.0
		_shift_left = _SHIFT_SECONDS


## Drehmomentverlauf eines aufgeladenen Reihensechszylinders, 1 = Höchstmoment.
static func torque_at(engine_rpm: float) -> float:
	if engine_rpm < 1000.0:
		return lerpf(0.55, 1.0, clampf((engine_rpm - 500.0) / 500.0, 0.0, 1.0))
	if engine_rpm < 1500.0:
		return 1.0
	return lerpf(1.0, 0.0, clampf((engine_rpm - 1500.0) / 850.0, 0.0, 1.0) ** 1.6)


func _electric_torque(speed: float) -> float:
	var limit: float = _spec.power_kw * 1000.0 * _EFFICIENCY / maxf(absf(speed), 2.0)
	var force: float = minf(limit, _spec.total_mass() * 3.0)
	if _throttle < 0.05:
		# Rekuperation bremst sanft bis zum Ausrollen.
		var recovery: float = _spec.total_mass() * 0.45 * clampf((speed - 0.8) / 3.0, 0.0, 1.0)
		load_share = -recovery * maxf(speed, 0.0) / (_spec.power_kw * 1000.0)
		return -recovery * _spec.wheel_radius
	load_share = _throttle * minf(1.0, force * absf(speed) / (_spec.power_kw * 1000.0))
	return force * _throttle * _spec.wheel_radius
