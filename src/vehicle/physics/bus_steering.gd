class_name BusSteering
extends RefCounted
## Lenkanlage: Lenkgeschwindigkeit, tempoabhängiger Einschlag und Radwinkel nach Ackermann.

## Querbeschleunigung, die der volle Lenkwunsch höchstens hervorruft: im Ort und auf Glätte ruhig,
## auf griffiger Landstraße mehr, damit auch zügig gefahrene Kurven gelingen.
const _LATERAL_LIMIT: float = 3.3
const _LATERAL_LIMIT_FAST: float = 4.3
## Zwischen 50 und 62 km/h wächst die Grenze an.
const _FAST_FROM: float = 13.9
const _FAST_FULL: float = 17.2
## Haftung, ab der es mehr sein darf, und ab der es die volle Zugabe gibt. Schnee liegt darunter.
const _SLIPPERY: float = 0.45
const _GRIPPY: float = 0.7
## Zugabe beim Wenden und Rangieren: bis 5 km/h ganz, ab 12 km/h nichts mehr.
const _CRAWL_EXTRA: float = deg_to_rad(6.0)
const _CRAWL_FULL: float = 1.45
const _CRAWL_GONE: float = 3.35
## Zwischen diesen Knickwinkeln läuft die Zugabe aus, sonst schlügen die Gelenke im Kreis an.
const _FOLD_FROM: float = deg_to_rad(34.0)
const _FOLD_GONE: float = deg_to_rad(47.0)
## Von der Mitte bis zum Anschlag und, auch beim Gegenlenken, zurück zur Mitte.
const _LOCK_SECONDS: float = 1.9
const _RETURN_SECONDS: float = 1.3
## Oberhalb davon stellt sich die Nachlaufachse geradeaus.
const _TAG_LOCK_SPEED: float = 11.0
const _TAG_FADE_SPEED: float = 4.0
## Lenkradumdrehungen von Anschlag zu Anschlag (halbseitig).
const WHEEL_TURNS: float = 2.1

## Mittlerer Einschlag der Vorderräder nach rechts in Radiant.
var angle: float = 0.0
## Haftung der Fahrbahn gegenüber trockenem Asphalt.
var grip: float = 1.0
## Größter Knickwinkel der Gelenke in Radiant.
var fold: float = 0.0

var _spec: BusSpec
var _maximum: float


func _init(spec: BusSpec) -> void:
	_spec = spec
	_maximum = deg_to_rad(spec.max_steer_degrees)


func reset() -> void:
	angle = 0.0
	fold = 0.0


## Drehwinkel des Lenkrads in Radiant, rechts positiv.
func wheel_angle() -> float:
	return angle / _maximum * WHEEL_TURNS * TAU


## Größter Einschlag bei diesem Tempo: am Anschlag der Räder oder weniger, damit der Bus in der
## Spur bleibt.
func limit_at(speed: float) -> float:
	var extra: float = smoothstep(_FAST_FROM, _FAST_FULL, absf(speed)) * smoothstep(_SLIPPERY, _GRIPPY, grip)
	var curvature: float = lerpf(_LATERAL_LIMIT, _LATERAL_LIMIT_FAST, extra) / maxf(speed * speed, 0.1)
	return minf(_lock_at(speed), atan(curvature * _spec.steering_base()))


## Anschlag der Räder; beim Rangieren weiter außen.
func _lock_at(speed: float) -> float:
	var crawl: float = 1.0 - smoothstep(_CRAWL_FULL, _CRAWL_GONE, absf(speed))
	return _maximum + _CRAWL_EXTRA * crawl * (1.0 - smoothstep(_FOLD_FROM, _FOLD_GONE, fold))


## Einschlag im Verhältnis zum größten, der bei diesem Tempo möglich ist; rechts positiv.
func share(speed: float) -> float:
	return clampf(angle / limit_at(speed), -1.0, 1.0)


## Nachlauf der Vorderräder: Je schneller der Bus fährt, desto eher stellen sie sich losgelassen
## gerade. 1 im Stand.
func caster(speed: float) -> float:
	return sqrt(_lock_at(0.0) / limit_at(speed))


func update(wish: float, speed: float, delta: float) -> void:
	var target: float = clampf(wish, -1.0, 1.0) * limit_at(speed)
	var is_returning: bool = target * angle < 0.0 or absf(target) < absf(angle)
	var seconds: float = _RETURN_SECONDS if is_returning else _LOCK_SECONDS
	# Bei höherem Tempo wird ruhiger gelenkt.
	var rate: float = _lock_at(speed) / seconds / (1.0 + absf(speed) / 14.0)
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
