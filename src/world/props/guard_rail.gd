class_name GuardRail
extends RefCounted
## Schutzplanken entlang einer Straße: im Mittelstreifen der Autobahn und überall, wo die Böschung
## steil abfällt. Freie Enden senken sich in den Boden ab.

const _POST_SPACING: float = 4.0
## Abstand vom Fahrbahnrand.
const _GAP: float = 0.5
## Länge der Absenkung und wie tief die Planke am Ende verschwindet.
const _RAMP: float = 12.0
const _SUNK: float = 0.95
## Kürzere Stücke lohnen sich nicht. Zugleich so weit reicht der Blick über die Kachel hinaus.
const _SHORTEST: float = 24.0
## Doppelwelle: vier schräge Bahnen übereinander, Abstand vom Pfosten und Höhe.
const _PROFILE: Array[Vector2] = [
	Vector2(0.0, 0.75), Vector2(0.08, 0.69), Vector2(0.08, 0.63), Vector2(0.01, 0.59),
	Vector2(0.08, 0.55), Vector2(0.08, 0.49), Vector2(0.0, 0.43)
]


## Zusammenhängende Planke auf einer Seite; unendlich, wo sie außer Sicht weiterläuft.
class Run:
	extends RefCounted
	var start: float
	var end: float

	func length() -> float:
		return end - start

	func ramp() -> float:
		return minf(_RAMP, length() * 0.4)

	## Wie tief die Planke in [param distance] Metern Strecke abgesenkt ist.
	func drop_at(distance: float) -> float:
		return _SUNK * clampf(1.0 - minf(distance - start, end - distance) / ramp(), 0.0, 1.0)


var _geometry: RoadGeometry
var _world: WorldData
var _index: WorldIndex


func _init(geometry: RoadGeometry, world: WorldData, index: WorldIndex) -> void:
	_geometry = geometry
	_world = world
	_index = index


## Schutzplanken und Leitpfosten stehen nur außerhalb der Orte.
static func is_rural(segment: RoadSegment) -> bool:
	return segment.road_class <= WorldTypes.RoadClass.MINOR and not segment.in_town


## Baut die Planken zwischen zwei Punkten der Straße.
func add(target: SurfaceBuilder, origin: Vector3, from: int, to: int) -> void:
	if _geometry.segment.bridge:
		return
	for side: float in [-1.0, 1.0] as Array[float]:
		for run: Run in runs(from, to, side):
			_build(target, origin, run, side, _geometry.distances[from], _geometry.distances[to])


## Alle Planken einer Seite, die den Abschnitt zwischen zwei Punkten berühren.
func runs(from: int, to: int, side: float) -> Array[Run]:
	var distances: PackedFloat32Array = _geometry.distances
	var last: int = distances.size() - 1
	var first_step: int = from + 1
	while first_step > 1 and distances[from] - distances[first_step - 1] < _SHORTEST:
		first_step -= 1
	var last_step: int = to
	while last_step < last and distances[last_step] - distances[to] < _SHORTEST:
		last_step += 1
	var result: Array[Run] = []
	var current: Run = null
	for step: int in range(first_step, last_step + 1):
		if not _is_wanted(step, side):
			current = null
			continue
		if current == null:
			current = Run.new()
			current.start = distances[step - 1]
			if (step == first_step and step > 1) or (step == 1 and _continues(false, side)):
				current.start = -INF
			result.append(current)
		current.end = distances[step]
		if (step == last_step and step < last) or (step == last and _continues(true, side)):
			current.end = INF
	return result.filter(func(run: Run) -> bool: return run.length() >= _SHORTEST)


func _is_wanted(step: int, side: float) -> bool:
	var start: float = _geometry.distances[step - 1]
	var end: float = _geometry.distances[step]
	if not _is_needed(_geometry, (start + end) * 0.5, side):
		return false
	# Vor Bussteigen und Gehwegen stünde sie den Leuten im Weg.
	for at: float in [start, (start + end) * 0.5, end] as Array[float]:
		if is_paved_beside(at, side, true):
			return false
	return true


## Ob neben der Fahrbahn ein Warteplatz, ein Gehweg oder eine andere Fahrbahn liegt. Die Planken
## einer Autobahn ([param is_rail]) laufen im engen Mittelstreifen und an Betriebszufahrten weiter.
func is_paved_beside(distance: float, side: float, is_rail: bool = false) -> bool:
	const BESIDE: float = 0.75
	const REACH: float = 9.0
	const LEVEL: float = 1.5
	const ROOM: float = 0.35
	var edge: Vector3 = _geometry.sample(distance, side * (_geometry.half_at(distance) + BESIDE))
	var lane: RoadSpot = _index.lane_at(edge, _geometry, LEVEL, ROOM)
	if lane != null:
		return not is_rail or not _is_motorway(_geometry) or not _leaves_rail(lane, distance)
	var place: Vector2 = Vector2(edge.x, edge.z)
	var spot: RoadSpot = _index.road_spot(place, REACH)
	# Unter einer Brücke zählt deren Gehweg nicht, und an der Autobahn gibt es keinen.
	if spot == null or absf(spot.at(0.0, 0.0).y - edge.y) > LEVEL or _is_motorway(spot.geometry):
		return false
	if _is_motorway(_geometry) and spot.geometry.segment.road_class == WorldTypes.RoadClass.SERVICE:
		return false
	return not is_nan(spot.standing_height(_index.kerb_plan(WorldStreamer.tile_of(place))))


## Gegenfahrbahn, Betriebszufahrt oder die eigene Fahrbahn hinter dem Ende des Abschnitts.
func _leaves_rail(lane: RoadSpot, distance: float) -> bool:
	var other: RoadSegment = lane.geometry.segment
	if other.road_class == WorldTypes.RoadClass.SERVICE:
		return true
	if not _is_motorway(lane.geometry):
		return false
	var own: RoadSegment = _geometry.segment
	if other.start_node == own.end_node or other.end_node == own.start_node:
		return true
	var ahead: Vector3 = _geometry.sample(distance + 0.5, 0.0) - _geometry.sample(distance - 0.5, 0.0)
	return lane.heading().dot(ahead) < 0.0


static func _is_motorway(geometry: RoadGeometry) -> bool:
	return geometry.segment.road_class == WorldTypes.RoadClass.MOTORWAY


func _is_needed(geometry: RoadGeometry, distance: float, side: float) -> bool:
	var is_motorway: bool = _is_motorway(geometry)
	if is_motorway and side < 0.0:
		return true
	var half: float = geometry.half_at(distance)
	var edge: Vector3 = geometry.sample(distance, side * half)
	var beyond: Vector3 = geometry.sample(distance, side * (half + 7.0))
	return edge.y - _world.height_at(Vector2(beyond.x, beyond.z)) > (1.6 if is_motorway else 2.6)


## Ob die Planke hinter dem Ende des Abschnitts auf der nächsten Straße oder Brücke weiterläuft.
func _continues(at_end: bool, side: float) -> bool:
	const AHEAD: float = 4.0
	const REACH: float = 3.0
	var edge: float = _geometry.length() if at_end else 0.0
	var beyond: Vector3 = _geometry.sample(edge + (AHEAD if at_end else -AHEAD), 0.0)
	# Eine Auffahrt daneben setzt die Hauptstraße nicht fort.
	var spot: RoadSpot = _index.road_spot(Vector2(beyond.x, beyond.z), REACH, _geometry.segment.road_class)
	if spot == null or spot.geometry == _geometry:
		return false
	if not is_rural(spot.geometry.segment):
		return false
	if spot.geometry.segment.bridge:
		return true
	var is_same_way: bool = spot.heading().dot(_geometry.sample(edge + 1.0, 0.0) - _geometry.sample(edge - 1.0, 0.0)) > 0.0
	return _is_needed(spot.geometry, spot.distance, side if is_same_way else -side)


func _build(
	target: SurfaceBuilder, origin: Vector3, run: Run, side: float, low: float, high: float
) -> void:
	var from: float = maxf(run.start, low)
	var to: float = minf(run.end, high)
	if from >= to:
		return
	var places: PackedFloat32Array = [from, to]
	for bend: float in [run.start + run.ramp(), run.end - run.ramp()] as Array[float]:
		if bend > from and bend < to:
			places.append(bend)
	for distance: float in _geometry.distances:
		if distance > from and distance < to:
			places.append(distance)
	places.sort()
	for index: int in range(1, places.size()):
		if places[index] - places[index - 1] > 0.01:
			_add_piece(target, origin, run, side, places[index - 1], places[index])
	var next: float = ceilf(from / _POST_SPACING) * _POST_SPACING
	while next < to:
		var drop: float = run.drop_at(next)
		if drop < 0.6:
			var foot: Vector3 = _foot(next, side) - origin - _toward(next, side) * 0.05
			target.add_tube(foot + Vector3.DOWN * 0.7, foot + Vector3.UP * (0.72 - drop), 0.05, 0.05, 4)
		next += _POST_SPACING


func _add_piece(
	target: SurfaceBuilder, origin: Vector3, run: Run, side: float, from: float, to: float
) -> void:
	var a: Vector3 = _foot(from, side) + Vector3.DOWN * run.drop_at(from) - origin
	var b: Vector3 = _foot(to, side) + Vector3.DOWN * run.drop_at(to) - origin
	var toward: Vector3 = _toward(from, side)
	for strip: int in _PROFILE.size() - 1:
		var high: Vector3 = toward * _PROFILE[strip].x + Vector3.UP * _PROFILE[strip].y
		var low: Vector3 = toward * _PROFILE[strip + 1].x + Vector3.UP * _PROFILE[strip + 1].y
		target.add_quad(a + high, b + high, b + low, a + low, Rect2(0.0, 0.0, 1.0, 1.0))
		target.add_quad(b + high, a + high, a + low, b + low, Rect2(0.0, 0.0, 1.0, 1.0))


func _foot(distance: float, side: float) -> Vector3:
	return _geometry.sample(distance, side * (_geometry.half_at(distance) + gap_at(distance, side)))


## Abstand der Planke vom Fahrbahnrand. In schmalen Mittelstreifen teilen sich beide Seiten den Platz.
func gap_at(distance: float, side: float) -> float:
	const BEYOND: float = 1.5
	const REACH: float = 10.0
	const APART: float = 0.1
	if side > 0.0 or not _is_motorway(_geometry):
		return _GAP
	var half: float = _geometry.half_at(distance)
	var place: Vector3 = _geometry.sample(distance, side * (half + BEYOND))
	var spot: RoadSpot = _index.road_spot(Vector2(place.x, place.z), REACH, WorldTypes.RoadClass.MOTORWAY)
	if spot == null or spot.geometry == _geometry or absf(spot.offset) > spot.half():
		return _GAP
	var edge: Vector3 = _geometry.sample(distance, side * half)
	var opposite: Vector3 = spot.at(0.0, signf(spot.offset) * spot.half())
	var room: float = Vector2(edge.x - opposite.x, edge.z - opposite.z).length()
	# Liegt die Stelle schon auf der Gegenfahrbahn, zeigt der Versatz weiterhin zu uns.
	return clampf(room * 0.5 - APART, APART, _GAP)


## Waagerecht zur Fahrbahn hin.
func _toward(distance: float, side: float) -> Vector3:
	return (_geometry.sample(distance, 0.0) - _geometry.sample(distance, side)).normalized()
