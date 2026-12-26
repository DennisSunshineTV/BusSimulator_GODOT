class_name SweepClearer
extends RefCounted
## Räumt Masten, Schilder und Bäume aus dem Bereich, über den die Busse auf ihren Linienwegen
## schwenken. In engen Kurven reicht der Überhang weit über die Fahrbahn hinaus. Die Dinge rücken
## zur Seite; wo auch dort eine Linie fährt oder ein Haus steht, fallen sie weg.

## Maße des Normalbusses: Radstand, Überhang vor der Vorderachse und hinter der Hinterachse.
const _WHEELBASE: float = 5.9
const _AHEAD: float = 2.9
const _BEHIND: float = 3.4
## Halbe Breite mit Spiegeln und Spielraum.
const _HALF_WIDTH: float = 1.55
## Abstand von der Wagenmitte nach dem Verrücken.
const _MOVED: float = 1.8
const _STEP: float = 0.5
const _CELL: float = 12.0
const _ROUNDS: int = 3


## Stellung des Wagens auf dem Linienweg: Ort der Hinterachse und Fahrtrichtung.
class Pose:
	extends RefCounted
	var rear: Vector2
	var ahead: Vector2


var moved: int = 0
var removed: int = 0

var _world: WorldData
var _index: WorldIndex
var _poses: Dictionary[Vector2i, Array] = {}


func _init(world: WorldData, index: WorldIndex, routes: Array[LineRoute]) -> void:
	_world = world
	_index = index
	for route: LineRoute in routes:
		# Die Vorderachse folgt der Linie, die Hinterachse läuft in Kurven weiter innen nach.
		var rear: Vector2 = _flat(route.point_at(0.0))
		var distance: float = _WHEELBASE
		while distance < route.length():
			var front: Vector2 = _flat(route.point_at(distance))
			var pose: Pose = Pose.new()
			pose.ahead = (front - rear).normalized()
			rear = front - pose.ahead * _WHEELBASE
			pose.rear = rear
			var here: Array = _poses.get_or_add(_cell(pose.rear), [])
			here.append(pose)
			distance += _STEP


func clear() -> void:
	var points: Array[WorldPoint] = []
	for point: WorldPoint in _world.points:
		var from: Vector2 = _flat(point.position)
		var reach: float = _reach_of(point.kind)
		var place: Vector2 = from if reach < 0.0 else _free_place(from, reach + _tightness(from))
		if not place.is_finite():
			continue
		if place != from:
			point.position = Vector3(place.x, _world.height_at(place), place.y)
		points.append(point)
	_world.points = points
	var fixtures: PackedVector3Array = []
	var kinds: PackedByteArray = []
	for number: int in _world.fixtures.size():
		var item: Vector3 = _world.fixtures[number]
		var place: Vector2 = _free_place(Vector2(item.x, item.y), 0.3)
		if place.is_finite():
			fixtures.append(Vector3(place.x, place.y, item.z))
			kinds.append(_world.fixture_kinds[number])
	_world.fixtures = fixtures
	_world.fixture_kinds = kinds


## Ob in der Nähe überhaupt eine Linie fährt.
func has_buses_near(area: Rect2) -> bool:
	var first: Vector2i = _cell(area.position)
	var last: Vector2i = _cell(area.end)
	for x: int in range(first.x - 1, last.x + 2):
		for y: int in range(first.y - 1, last.y + 2):
			if _poses.has(Vector2i(x, y)):
				return true
	return false


## Halbe Breite des Gegenstands; negativ, wenn er flach auf der Fahrbahn liegt.
static func _reach_of(kind: WorldTypes.PointKind) -> float:
	match kind:
		WorldTypes.PointKind.CROSSING, WorldTypes.PointKind.CLOSURE:
			return -1.0
		WorldTypes.PointKind.POWER_TOWER:
			return 2.6
		WorldTypes.PointKind.BENCH:
			return 0.5
		WorldTypes.PointKind.LAMP, WorldTypes.PointKind.TREE:
			return 0.15
	# Schildtafeln ragen über ihren Mast hinaus.
	return 0.45


## Zusätzlicher Abstand in schmalen Gassen: Zwischen Hausecken trifft kein Bus genau seine Linie.
func _tightness(place: Vector2) -> float:
	const REACH: float = 8.0
	const EASY: float = 2.0
	const MOST: float = 0.8
	var spot: RoadSpot = _index.road_spot(place, REACH)
	return clampf(EASY - spot.half(), 0.0, MOST) if spot != null else 0.0


## Der Ort selbst, ein Ort daneben oder INF, wenn ringsum Busse fahren.
func _free_place(from: Vector2, reach: float) -> Vector2:
	var place: Vector2 = from
	for _round: int in _ROUNDS:
		var push: Vector2 = push_at(place, reach)
		if push == Vector2.ZERO and place == from:
			return place
		if push == Vector2.ZERO and not _is_taken(place):
			moved += 1
			return place
		place += push
	removed += 1
	return Vector2.INF


## Ob dort ein Haus steht oder eine Fahrbahn verläuft.
func _is_taken(place: Vector2) -> bool:
	const REACH: float = 8.0
	if _index.is_inside_building(place):
		return true
	var spot: RoadSpot = _index.road_spot(place, REACH)
	return spot != null and absf(spot.offset) < spot.half()


## Weitester Schritt zur Seite, den ein vorbeifahrender Bus verlangt.
func push_at(place: Vector2, reach: float) -> Vector2:
	var result: Vector2 = Vector2.ZERO
	var cell: Vector2i = _cell(place)
	for x: int in range(cell.x - 1, cell.x + 2):
		for y: int in range(cell.y - 1, cell.y + 2):
			for pose: Pose in _poses.get(Vector2i(x, y), []):
				var offset: Vector2 = place - pose.rear
				var along: float = offset.dot(pose.ahead)
				if along < -_BEHIND - reach or along > _WHEELBASE + _AHEAD + reach:
					continue
				var side: Vector2 = pose.ahead.orthogonal()
				var beside: float = offset.dot(side)
				if absf(beside) >= _HALF_WIDTH + reach:
					continue
				var step: Vector2 = side * (signf(beside) * (_MOVED + reach) - beside)
				if step.length_squared() > result.length_squared():
					result = step
	return result


static func _flat(place: Vector3) -> Vector2:
	return Vector2(place.x, place.z)


static func _cell(place: Vector2) -> Vector2i:
	return Vector2i((place / _CELL).floor())
