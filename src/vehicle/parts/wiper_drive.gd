class_name WiperDrive
extends RefCounted
## Scheibenwischer mit Regensensor, Intervall und zwei Stufen.
##
## Ein Hub läuft von der Ruhelage außen zur Scheibenmitte und zurück. Der Scheibenshader
## leitet aus diesem Zustand ab, wann jede Stelle zuletzt gewischt wurde.

enum Mode { AUTOMATIC, OFF, INTERVAL, SLOW, FAST }

const NAMES: PackedStringArray = ["Regensensor", "aus", "Intervall", "Stufe 1", "Stufe 2"]
const _SLOW_SECONDS: float = 0.95
const _FAST_SECONDS: float = 0.6
const _INTERVAL_SECONDS: float = 3.6
## Sensorschwellen für die Wassermenge auf der Scheibe.
const _INTERVAL_WATER: float = 0.04
const _SLOW_RATE: float = 0.25
const _FAST_RATE: float = 0.75

var mode: Mode = Mode.AUTOMATIC
## Fortschritt des Hubs von 0 (Ruhelage) bis 1, gleichmäßig in der Zeit.
var progress: float = 0.0
## 1 auf dem Weg zur Mitte, -1 zurück.
var direction: float = 1.0
var parked_seconds: float = 100.0
var stroke_seconds: float = _SLOW_SECONDS
## Wasser auf nie gewischten Flächen, 0 bis 1.
var water: float = 0.0


func cycle() -> String:
	mode = ((mode + 1) % Mode.size()) as Mode
	return NAMES[mode]


## Schreibt Wasser und Hub fort. [param rate] ist der Niederschlag auf der Scheibe von 0 bis 1.
func update(delta: float, rate: float) -> void:
	if rate > 0.0:
		water = minf(1.0, water + rate * delta * 0.22)
	else:
		water = maxf(0.0, water - delta * 0.02)
	var wanted: Mode = _wanted(rate)
	if progress <= 0.0 and direction > 0.0:
		parked_seconds += delta
		var pause: float = _INTERVAL_SECONDS if wanted == Mode.INTERVAL else 0.0
		if wanted == Mode.OFF or parked_seconds < pause:
			return
		stroke_seconds = _FAST_SECONDS if wanted == Mode.FAST else _SLOW_SECONDS
	progress += direction * delta / stroke_seconds
	if progress >= 1.0:
		progress = 1.0
		direction = -1.0
	elif progress <= 0.0:
		progress = 0.0
		direction = 1.0
		parked_seconds = 0.0


func _wanted(rate: float) -> Mode:
	if mode != Mode.AUTOMATIC:
		return mode
	if rate >= _FAST_RATE:
		return Mode.FAST
	if rate >= _SLOW_RATE:
		return Mode.SLOW
	return Mode.INTERVAL if rate > 0.0 and water > _INTERVAL_WATER else Mode.OFF


## Lage der Wischer von 0 bis 1 mit sanftem Umkehren.
func share() -> float:
	return 0.5 - 0.5 * cos(PI * progress)


func reset() -> void:
	progress = 0.0
	direction = 1.0
	parked_seconds = 100.0
