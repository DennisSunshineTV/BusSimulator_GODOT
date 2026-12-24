class_name GradientLimiter
extends RefCounted
## Begrenzt die Steigung der Straßen, indem sich die Enden steiler Verbindungen annähern.

const _PASSES: int = 250

## Je Verbindung: Enden, größter Höhenunterschied, Anteil des ersten Endes am Ausgleich.
var _from: PackedInt32Array = []
var _to: PackedInt32Array = []
var _rise: PackedFloat32Array = []
var _share: PackedFloat32Array = []
## Nummern der Verbindungen je Stützpunkt.
var _at: Array[PackedInt32Array] = []


func _init(sample_count: int) -> void:
	for _sample: int in sample_count:
		_at.append(PackedInt32Array())


## Begrenzt eine Verbindung auf [param rise] Meter. Ein festes Ende gibt nicht nach.
func add(from: int, to: int, rise: float, is_from_fixed: bool, is_to_fixed: bool) -> void:
	if is_from_fixed and is_to_fixed:
		return
	_at[from].append(_from.size())
	_at[to].append(_from.size())
	_from.append(from)
	_to.append(to)
	_rise.append(rise)
	_share.append(0.0 if is_from_fixed else (1.0 if is_to_fixed else 0.5))


## Nach dem ersten Durchgang zählen nur noch Verbindungen, an denen sich etwas verschoben hat.
func limit(heights: PackedFloat32Array) -> void:
	const TOLERANCE: float = 0.002
	var open: PackedInt32Array = PackedInt32Array(range(_from.size()))
	for _pass: int in _PASSES:
		var touched: Dictionary[int, bool] = {}
		for number: int in open:
			var from: int = _from[number]
			var to: int = _to[number]
			var rise: float = heights[to] - heights[from]
			var excess: float = absf(rise) - _rise[number]
			if excess <= TOLERANCE:
				continue
			var shift: float = signf(rise) * excess
			heights[from] += shift * _share[number]
			heights[to] -= shift * (1.0 - _share[number])
			touched[from] = true
			touched[to] = true
		if touched.is_empty():
			return
		var next: Dictionary[int, bool] = {}
		for sample: int in touched:
			for number: int in _at[sample]:
				next[number] = true
		open = PackedInt32Array(next.keys())
