class_name BellRinger
extends RefCounted
## Läutewerk der Pfarrkirchen: Viertelstunden, volle Stunden und Läuten um zwölf und achtzehn Uhr.


## Ein Schlag: Glocke (0 ist die größte) und Pause in Sekunden bis zum nächsten.
class Stroke:
	extends RefCounted
	var bell: int
	var pause: float

	func _init(p_bell: int, p_pause: float) -> void:
		bell = p_bell
		pause = p_pause


## Nachts schweigt die Turmuhr.
const _FROM_HOUR: int = 6
const _TO_HOUR: int = 22
const _RINGING_HOURS: Array[int] = [12, 18]
const _RINGING_SECONDS: float = 75.0
const _SWING: float = 1.9


## Alle Schläge zu einer Viertelstunde des Tages (0 bis 95).
static func strokes_at(quarter: int) -> Array[Stroke]:
	var result: Array[Stroke] = []
	@warning_ignore("integer_division")
	var hour: int = quarter / 4
	if hour < _FROM_HOUR or hour > _TO_HOUR or (hour == _TO_HOUR and quarter % 4 > 0):
		return result
	var part: int = quarter % 4
	for count: int in part if part > 0 else 4:
		result.append(Stroke.new(2, 0.7))
		result.append(Stroke.new(1, 1.6))
	if part > 0:
		return result
	result[-1].pause = 2.6
	for count: int in 12 if hour % 12 == 0 else hour % 12:
		result.append(Stroke.new(0, 2.4))
	if hour in _RINGING_HOURS:
		result[-1].pause = 6.0
		_ring(result)
	return result


## Schwingende Glocken laufen auseinander, weil jede ihren eigenen Takt hat.
static func _ring(result: Array[Stroke]) -> void:
	var times: PackedVector2Array = []
	for bell: int in 2:
		var time: float = bell * 1.3
		while time < _RINGING_SECONDS:
			times.append(Vector2(time, bell))
			time += _SWING / (1.0 + 0.11 * bell) * 0.5
	times.sort()
	for index: int in times.size():
		var pause: float = times[index + 1].x - times[index].x if index + 1 < times.size() else 0.0
		result.append(Stroke.new(int(times[index].y), pause))


var _quarter: int = -1
var _strokes: Array[Stroke] = []
var _wait: float = 0.0


## Folgt der Uhr und nennt die Glocke, die in diesem Bild anschlägt, oder −1.
func update(hours: float, delta: float) -> int:
	var quarter: int = floori(hours * 4.0) % 96
	if quarter != _quarter:
		# Nach einem Zeitsprung oder im Zeitraffer schlägt die Uhr nichts nach.
		if quarter == (_quarter + 1) % 96 and _quarter >= 0 and _strokes.is_empty():
			_strokes = strokes_at(quarter)
			_wait = 0.0
		_quarter = quarter
	if _strokes.is_empty():
		return -1
	_wait -= delta
	if _wait > 0.0:
		return -1
	var stroke: Stroke = _strokes.pop_front()
	_wait = maxf(_wait + stroke.pause, 0.0)
	return stroke.bell
