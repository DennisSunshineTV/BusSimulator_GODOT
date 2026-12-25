class_name BorderWatch
extends RefCounted
## Sagt dem Fahrer Bescheid, wenn er auf eine Sperre oder den Rand des Spielgebiets zufährt.

signal notice(text: String)

const _SECONDS: float = 0.5
const _CLOSURE_REACH: float = 80.0
const _BORDER_REACH: float = 16.0
## Erst nach diesem Abstand zu allen Sperren und Rändern gibt es wieder einen Hinweis.
const _REST: float = 130.0
## Bereich hinter einer Sperre, aus dem der Bus vor sie zurückgesetzt wird.
const _BEHIND_LENGTH: float = 270.0
const _BEHIND_WIDTH: float = 25.0

var _border: WorldBorder
var _closures: Array[WorldPoint] = []
var _age: float = 0.0
var _is_told: bool = false


static func create(world: WorldData, border: WorldBorder) -> BorderWatch:
	var watch: BorderWatch = BorderWatch.new()
	watch._border = border
	watch._closures = world.points.filter(
		func(point: WorldPoint) -> bool: return point.kind == WorldTypes.PointKind.CLOSURE
	)
	return watch


## [param heading] ist die Blickrichtung des Busses.
func update(delta: float, place: Vector2, heading: Vector2) -> void:
	_age += delta
	if _age < _SECONDS:
		return
	_age = 0.0
	var nearest: float = _border.distance_to(place) + _CLOSURE_REACH
	var is_ahead: bool = false
	for closure: WorldPoint in _closures:
		var toward: Vector2 = place_of(closure) - place
		var away: float = toward.length()
		nearest = minf(nearest, away)
		is_ahead = is_ahead or (away < _CLOSURE_REACH and toward.dot(heading) > away * 0.7)
	if nearest > _REST:
		_is_told = false
	if _is_told:
		return
	if is_ahead:
		notice.emit("Straße gesperrt: Hier endet das Spielgebiet")
		_is_told = true
	elif _border.distance_to(place) < _BORDER_REACH:
		notice.emit("Hier endet das Spielgebiet")
		_is_told = true


## Sperre, hinter der [param place] liegt, oder [code]null[/code].
func closure_before(place: Vector2) -> WorldPoint:
	for closure: WorldPoint in _closures:
		var away: Vector2 = place - place_of(closure)
		var behind: float = -away.dot(closure.facing)
		if behind > 0.0 and behind < _BEHIND_LENGTH and absf(away.cross(closure.facing)) < _BEHIND_WIDTH:
			return closure
	return null


static func place_of(closure: WorldPoint) -> Vector2:
	return Vector2(closure.position.x, closure.position.z)
