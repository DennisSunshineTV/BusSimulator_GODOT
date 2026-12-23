class_name FrameStatistics
extends RefCounted
## Ringpuffer für Bildzeiten mit Auswertung von Durchschnitt und Ausreißern.

var _samples: PackedFloat32Array = []
var _capacity: int
var _next: int = 0


func _init(capacity: int) -> void:
	assert(capacity > 0)
	_capacity = capacity


func add(milliseconds: float) -> void:
	if _samples.size() < _capacity:
		_samples.append(milliseconds)
	else:
		_samples[_next] = milliseconds
	_next = (_next + 1) % _capacity


func clear() -> void:
	_samples.clear()
	_next = 0


func count() -> int:
	return _samples.size()


func average() -> float:
	if _samples.is_empty():
		return 0.0
	var total: float = 0.0
	for sample: float in _samples:
		total += sample
	return total / _samples.size()


## Bildzeit, die der Anteil [param fraction] aller Bilder nicht überschreitet.
func percentile(fraction: float) -> float:
	if _samples.is_empty():
		return 0.0
	var sorted: PackedFloat32Array = _samples.duplicate()
	sorted.sort()
	return sorted[clampi(ceili(fraction * sorted.size()) - 1, 0, sorted.size() - 1)]


## Werte vom ältesten zum neuesten.
func chronological() -> PackedFloat32Array:
	if _samples.size() < _capacity:
		return _samples.duplicate()
	var ordered: PackedFloat32Array = _samples.slice(_next)
	ordered.append_array(_samples.slice(0, _next))
	return ordered


static func to_fps(milliseconds: float) -> float:
	return 1000.0 / milliseconds if milliseconds > 0.0 else 0.0
