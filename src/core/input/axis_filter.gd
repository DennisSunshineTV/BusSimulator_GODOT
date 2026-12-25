class_name AxisFilter
extends RefCounted
## Macht aus Tasten und Achsen einen weichen Bedienwert von -1 bis 1.
##
## Tasten laufen mit fester Geschwindigkeit auf den vollen Ausschlag zu und nach dem Loslassen
## wieder zurück. Achsen folgen über Totzone, Kennlinie und Glättung unmittelbar der Hand.

## Restausschlag, ab dem ein Stick als voll durchgedrückt gilt; viele erreichen 1 nicht ganz.
const _OUTER_ZONE: float = 0.03
const _CLOSE_ENOUGH: float = 0.0005

## Weg je Sekunde beim Drücken einer Taste, nach dem Loslassen und beim Drücken der Gegentaste.
var press_rate: float = 1.0
var release_rate: float = 1.0
var counter_rate: float = 1.0
## Zeitkonstante der Glättung für Achsen in Sekunden.
var smoothing: float = 0.0
var deadzone: float = 0.0
## Krümmung der Kennlinie; 1 ist linear, größere Werte wirken um die Mitte feiner.
var exponent: float = 1.0

var _digital: float = 0.0
var _analog: float = 0.0


func reset() -> void:
	_digital = 0.0
	_analog = 0.0


func update(digital: float, axis: float, delta: float) -> float:
	var rate: float = release_rate
	if digital * _digital < 0.0:
		rate = counter_rate
	elif absf(digital) > absf(_digital):
		rate = press_rate
	_digital = move_toward(_digital, digital, rate * delta)
	var target: float = shape(axis)
	_analog = lerpf(target, _analog, exp(-delta / smoothing)) if smoothing > 0.0 else target
	if absf(_analog - target) < _CLOSE_ENOUGH:
		_analog = target
	return value()


## Nimmt den Tastenweg auf [param most] zurück, wenn das Bediente noch nicht so weit war.
func cap_keys(most: float) -> void:
	_digital = clampf(_digital, -most, most)


## Letztes Ergebnis von [method update].
func value() -> float:
	return clampf(_digital + _analog, -1.0, 1.0)


## Kennlinie: Totzone abziehen, Rest auf den vollen Weg strecken und krümmen.
func shape(raw: float) -> float:
	var travel: float = clampf(
		(absf(raw) - deadzone) / maxf(1.0 - _OUTER_ZONE - deadzone, 0.01), 0.0, 1.0
	)
	return signf(raw) * pow(travel, exponent)
