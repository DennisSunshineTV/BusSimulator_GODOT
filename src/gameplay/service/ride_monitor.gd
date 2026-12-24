class_name RideMonitor
extends RefCounted
## Misst, wie sich die Fahrt für die Fahrgäste anfühlt, und meldet Tempoverstöße.

signal event(kind: Kind)

enum Kind { HARD_BRAKE, HARD_START, FAST_CORNER, SPEEDING }

## Beschleunigung in m/s², ab der stehende Fahrgäste den Halt verlieren.
const _LIMITS: Dictionary[Kind, float] = {
	Kind.HARD_BRAKE: 2.9, Kind.HARD_START: 1.9, Kind.FAST_CORNER: 3.0
}
## Trägheit der Messung; kurze Stöße der Federung zählen nicht.
const _LAG_SECONDS: float = 0.25
## Ein Ereignis zählt erst wieder, wenn so lange Ruhe war.
const _REST_SECONDS: float = 4.0
const _SPEED_TOLERANCE: float = 6.0
## Ab diesem Tempo in m/s gilt die Fahrtrichtung.
const _ROLLING: float = 0.5
const _SPEEDING_SECONDS: float = 3.0

## Anzahl der Ereignisse je [enum Kind].
var counts: Dictionary[Kind, int] = {}
## Geglättete Beschleunigung im Bus: x nach rechts, y nach vorn.
var acceleration: Vector2 = Vector2.ZERO

var _velocity: Vector3 = Vector3.INF
## 1 vorwärts, -1 rückwärts; beim Anhalten bleibt die letzte Fahrtrichtung gültig, sonst zählte
## das Zurückfedern als ruckartiges Anfahren.
var _direction: float = 1.0
var _rest: Dictionary[Kind, float] = {}
var _too_fast: float = 0.0


func _init() -> void:
	for kind: Kind in Kind.values():
		counts[kind] = 0
		_rest[kind] = 0.0


## Vergisst die letzte Geschwindigkeit, etwa nach dem Versetzen des Busses.
func reset() -> void:
	_velocity = Vector3.INF
	acceleration = Vector2.ZERO


func update(bus: Bus, limit_kmh: float, delta: float) -> void:
	var body: BusSection = bus.sections[0]
	var velocity: Vector3 = body.linear_velocity
	if _velocity == Vector3.INF:
		_velocity = velocity
		return
	var change: Vector3 = body.global_basis.inverse() * ((velocity - _velocity) / maxf(delta, 0.001))
	_velocity = velocity
	acceleration = acceleration.lerp(Vector2(change.x, -change.z), 1.0 - exp(-delta / _LAG_SECONDS))
	for kind: Kind in _rest:
		_rest[kind] = maxf(_rest[kind] - delta, 0.0)
	if absf(bus.speed) > _ROLLING:
		_direction = signf(bus.speed)
	_check(Kind.HARD_BRAKE, -acceleration.y * _direction)
	_check(Kind.HARD_START, acceleration.y * _direction)
	_check(Kind.FAST_CORNER, absf(acceleration.x))
	_too_fast = _too_fast + delta if bus.speed_kmh() > limit_kmh + _SPEED_TOLERANCE else 0.0
	if _too_fast > _SPEEDING_SECONDS:
		_too_fast = 0.0
		_report(Kind.SPEEDING)


func _check(kind: Kind, value: float) -> void:
	if value > _LIMITS[kind]:
		if _rest[kind] <= 0.0:
			_report(kind)
		_rest[kind] = _REST_SECONDS


func _report(kind: Kind) -> void:
	counts[kind] += 1
	event.emit(kind)
