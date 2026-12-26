class_name DoorSteps
extends RefCounted
## Podest und Stufen vor einer Tür. Sichtbare Treppe und Kollision richten sich beide danach.

const HEIGHT: float = 0.17
const DEPTH: float = 0.3
const LANDING: float = 1.0

## Höhe bis zum Boden am Fuß; negativ, wenn der Boden vor der Tür höher liegt.
var drop: float
## Platz vor der Tür, höchstens so viel, wie Podest und Stufen brauchen.
var room: float
## Ob die Stufen seitlich an der Wand hinabführen, weil davor eine Straße oder ein Fußweg liegt.
var goes_sideways: bool
## Bei seitlichen Stufen 1 in Laufrichtung der Wand, -1 dagegen.
var side: float = 1.0

var _model: BuildingModel
var _place: Vector3
var _out: Vector3


## [param place] ist die Mitte der Schwelle, [param right] die Laufrichtung der Wand und
## [param half] die halbe Breite des Podests.
static func before(model: BuildingModel, place: Vector3, right: Vector3, half: float) -> DoorSteps:
	var steps: DoorSteps = DoorSteps.new()
	steps._model = model
	steps._place = place
	steps._out = right.cross(Vector3.UP)
	steps.drop = steps._find_drop()
	var needed: float = LANDING + DEPTH * (maxf(ceilf(steps.drop / HEIGHT), 1.0) - 1.0)
	steps.room = steps._room(needed)
	steps.goes_sideways = steps.room < needed
	if steps.goes_sideways:
		steps.side = steps._find_side(right, half)
	return steps


## Am Hang reicht die Treppe bis zum Boden an ihrem Fuß.
func _find_drop() -> float:
	const PASSES: int = 5
	const LEAST: float = 0.03
	var result: float = _drop_at(LANDING + DEPTH)
	for _pass: int in PASSES:
		var reach: float = LANDING + DEPTH * maxf(ceilf(result / HEIGHT), 1.0)
		if _room(reach) < reach:
			break
		var lower: float = _drop_at(reach)
		if lower < result + LEAST:
			break
		result = lower
	return result


func _drop_at(ahead: float) -> float:
	var foot: Vector3 = _place + _out * ahead
	return _place.y - _model.surface_at(Vector2(foot.x, foot.z))


## Freier Platz bis zur Fahrbahn; Stufen laufen auch nicht über einen Fußweg hinweg.
func _room(wanted: float) -> float:
	const PROBE: float = 0.25
	var free: float = _model.room_before(_place, _out, wanted)
	var at: float = LANDING
	while at < free:
		if _model.is_on_path(_place + _out * at):
			return at
		at += PROBE
	return free


## Die Seite ohne Nachbarhaus im Weg.
func _find_side(right: Vector3, half: float) -> float:
	var reach: float = half + DEPTH * ceilf(drop / HEIGHT) + 0.4
	for way: float in [1.0, -1.0] as Array[float]:
		var is_free: bool = true
		for share: float in [0.5, 0.75, 1.0] as Array[float]:
			var foot: Vector3 = _place + right * way * reach * share + _out * 0.4
			is_free = is_free and not _model.is_beside_house(Vector2(foot.x, foot.z))
		if is_free:
			return way
	return 1.0
