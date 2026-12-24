class_name BusSteering
extends RefCounted
## Lenkanlage: Lenkgeschwindigkeit, tempoabhängiger Einschlag und Radwinkel nach Ackermann.

## Querbeschleunigung, die der volle Lenkwunsch höchstens hervorruft.
const _LATERAL_LIMIT: float = 2.9
const _LOCK_SECONDS: float = 1.9
const _RETURN_SECONDS: float = 1.3
## Oberhalb davon stellt sich die Nachlaufachse geradeaus.
const _TAG_LOCK_SPEED: float = 11.0
const _TAG_FADE_SPEED: float = 4.0
## Lenkradumdrehungen von Anschlag zu Anschlag (halbseitig).
const WHEEL_TURNS: float = 2.1

## Mittlerer Einschlag der Vorderräder nach rechts in Radiant.
var angle: float = 0.0

var _spec: BusSpec
var _maximum: float


func _init(spec: BusSpec) -> void:
	_spec = spec
	_maximum = deg_to_rad(spec.max_steer_degrees)


func reset() -> void:
	angle = 0.0


## Drehwinkel des Lenkrads in Radiant, rechts positiv.
func wheel_angle() -> float:
	return angle / _maximum * WHEEL_TURNS * TAU


func limit_at(speed: float) -> float:
	var curvature: float = _LATERAL_LIMIT / maxf(speed * speed, 0.1)
	return minf(_maximum, atan(curvature * _spec.steering_base()))


func update(wish: float, speed: float, delta: float) -> void:
	var target: float = clampf(wish, -1.0, 1.0) * limit_at(speed)
	var seconds: float = _RETURN_SECONDS if absf(target) < absf(angle) else _LOCK_SECONDS
	# Bei höherem Tempo wird ruhiger gelenkt.
	var rate: float = _maximum / seconds / (1.0 + absf(speed) / 14.0)
	angle = move_toward(angle, target, rate * delta)


## Einschlag eines Rads. [param offset] ist der Abstand rechts der Fahrzeugmitte.
func angle_for(axle: BusSpec.Axle, offset: float, speed: float) -> float:
	if absf(angle) < 0.0005:
		return 0.0
	var turn_radius: float = _spec.steering_base() / tan(angle)
	var lever: float = _spec.fixed_axle_station() - axle.station
	var result: float = atan(lever / (turn_radius - offset))
	if lever < 0.0:
		result *= clampf((_TAG_LOCK_SPEED - absf(speed)) / _TAG_FADE_SPEED, 0.0, 1.0)
	return result
