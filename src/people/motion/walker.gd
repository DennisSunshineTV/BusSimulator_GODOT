class_name Walker
extends RefCounted
## Führt einen Menschen über Teilstrecken in wechselnden Bezugssystemen, etwa vom Gehweg in
## einen Wagenteil und von dort in den nächsten.


## Teilstrecke. Der Mensch beginnt dort, wo er gerade steht.
class Leg:
	extends RefCounted
	var frame: Node3D
	var points: PackedVector3Array
	var speed: float
	## Feste Blickrichtung beim Seitwärtsgehen; ohne Angabe schaut er in Gehrichtung.
	var yaw: float = NAN

	func _init(p_frame: Node3D, p_points: PackedVector3Array, p_speed: float, p_yaw: float = NAN) -> void:
		frame = p_frame
		points = p_points
		speed = p_speed
		yaw = p_yaw


const _ACCELERATION: float = 2.4
const _TURN_RATE: float = 5.5
const _CORNER: float = 0.28
const _STANDING: float = 0.07

var person: Person
## Hält an, solange jemand im Weg steht.
var is_held: bool = false
var pace: float = 0.0

var _legs: Array[Leg] = []
var _path: PackedVector3Array = []
var _runs: PackedFloat32Array = []
var _along: float = 0.0
var _end_yaw: float = NAN


func _init(p_person: Person) -> void:
	person = p_person


## Beginnt einen Weg; am Ende dreht sich der Mensch zu [param end_yaw].
func go(legs: Array[Leg], end_yaw: float = NAN) -> void:
	_legs = legs
	_end_yaw = end_yaw
	_begin_leg()


func is_walking() -> bool:
	return not _legs.is_empty()


## Angekommen und in die gewünschte Richtung gedreht.
func has_arrived() -> bool:
	const TOLERANCE: float = 0.06
	return _legs.is_empty() and (
		is_nan(_end_yaw) or absf(angle_difference(person.rotation.y, _end_yaw)) < TOLERANCE
	)


func turn_to(yaw: float) -> void:
	_end_yaw = yaw


## Gehrichtung im Bezugssystem des Menschen.
func heading() -> Vector3:
	return Basis(Vector3.UP, person.rotation.y) * Vector3.FORWARD


func step(delta: float) -> void:
	if _legs.is_empty():
		pace = 0.0
		if not is_nan(_end_yaw):
			_turn(_end_yaw, delta)
		return
	var leg: Leg = _legs[0]
	var wanted: float = 0.0 if is_held else leg.speed
	if _legs.size() == 1:
		wanted = minf(wanted, sqrt(2.0 * _ACCELERATION * maxf(_runs[-1] - _along, 0.0)) + 0.04)
	pace = move_toward(pace, wanted, _ACCELERATION * delta)
	_along += pace * delta
	while _along >= _runs[-1]:
		var rest: float = _along - _runs[-1]
		person.position = _path[-1]
		_legs.pop_front()
		if _legs.is_empty():
			_rest()
			return
		_begin_leg()
		_along = rest
	person.position = _sample(_along)
	leg = _legs[0]
	if is_nan(leg.yaw):
		var ahead: Vector3 = _sample(_along + 0.22) - _sample(_along - 0.05)
		if Vector2(ahead.x, ahead.z).length_squared() > 0.0001:
			_turn(yaw_of(ahead), delta)
	else:
		_turn(leg.yaw, delta)
	_show_gait()


static func yaw_of(direction: Vector3) -> float:
	return atan2(-direction.x, -direction.z)


func _rest() -> void:
	pace = 0.0
	person.play(PersonClips.IDLE)


## Schrittlänge und Takt passen zum Tempo, damit die Füße nicht rutschen.
func _show_gait() -> void:
	var clips: PersonClips = person.model.clips
	if pace < _STANDING:
		person.play(PersonClips.IDLE)
	elif pace < lerpf(clips.shuffle_speed, clips.walk_speed, 0.45):
		person.play(PersonClips.SHUFFLE, 0.25, pace / clips.shuffle_speed)
	else:
		person.play(PersonClips.WALK, 0.25, pace / clips.walk_speed)


func _turn(yaw: float, delta: float) -> void:
	var here: float = person.rotation.y
	var away: float = angle_difference(here, yaw)
	var turned: float = clampf(away * 9.0, -_TURN_RATE, _TURN_RATE) * delta
	person.rotation = Vector3(0.0, here + (turned if absf(turned) < absf(away) else away), 0.0)


func _begin_leg() -> void:
	var leg: Leg = _legs[0]
	if person.get_parent() != leg.frame:
		var facing: Vector3 = person.global_basis * Vector3.FORWARD
		person.reparent(leg.frame, true)
		# Aufrecht gegenüber dem neuen Boden.
		person.basis = Basis(Vector3.UP, yaw_of(leg.frame.global_basis.inverse() * facing))
	var way: PackedVector3Array = [person.position]
	for point: Vector3 in leg.points:
		if point.distance_to(way[-1]) > 0.02:
			way.append(point)
	if way.size() == 1:
		way.append(way[0] + Vector3(0.0, 0.0, 0.001))
	_path = ShapeKit.rounded_path(way, _CORNER)
	_runs = [0.0]
	for index: int in range(1, _path.size()):
		_runs.append(_runs[-1] + maxf(_path[index].distance_to(_path[index - 1]), 0.00001))
	_along = 0.0


func _sample(along: float) -> Vector3:
	if along <= 0.0:
		return _path[0]
	var index: int = _runs.bsearch(along)
	if index >= _path.size():
		return _path[-1]
	return _path[index - 1].lerp(_path[index], (along - _runs[index - 1]) / (_runs[index] - _runs[index - 1]))
