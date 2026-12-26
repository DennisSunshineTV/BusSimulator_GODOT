class_name ClosurePlanner
extends RefCounted
## Sperrt alle Straßen, die aus dem Spielgebiet hinausführen: gleich hinter der letzten
## Kreuzung oder, wo diese weit weg ist, ein Stück vor dem Rand.

## Abstand vom Straßenende, wenn keine Kreuzung näher liegt.
const _DISTANCE: float = 90.0
const _MOTORWAY_DISTANCE: float = 250.0
## So weit hinter der Kreuzung bleibt Platz, um davor abzubiegen, auf Zufahrten weniger.
const _BEHIND_JUNCTION: float = 22.0
const _BEHIND_ACCESS: float = 9.0
## Die Straßen enden ein paar Meter jenseits des Rands.
const _LEAST: float = 9.0
## Manche hört schon kurz davor auf, weil die Karte dort keinen weiteren Punkt kennt.
const _MARGIN: float = 4.0
## Freier Abstand zu einer Kreuzungsfläche.
const _CLEAR: float = 3.0
## Was so weit vom Rand entfernt liegt, gehört sicher zum befahrbaren Netz.
const _INNER: float = 600.0

var points: Array[WorldPoint] = []
## Straßenabschnitte, auf denen eine Sperre steht.
var closed: Dictionary[RoadSegment, bool] = {}
## Straßenenden am Rand, die trotz der Sperren erreichbar bleiben.
var open_ends: int = 0

var _roads_at: Dictionary[int, Array] = {}
var _places: Dictionary[int, Vector2] = {}
var _outer_ends: Dictionary[int, bool] = {}
var _followed: Dictionary[RoadSegment, bool] = {}
var _closures: Dictionary[RoadSegment, WorldPoint] = {}
## Knoten, von dem aus der Verkehr an die Sperre des Abschnitts kommt.
var _inner_ends: Dictionary[RoadSegment, int] = {}


func plan(segments: Array[RoadSegment], bounds: Rect2) -> void:
	for segment: RoadSegment in segments:
		if segment.is_drivable():
			_register(segment, segment.start_node, segment.points[0])
			_register(segment, segment.end_node, segment.points[-1])
	for node: int in _roads_at:
		if _roads_at[node].size() == 1 and not bounds.grow(-_MARGIN).has_point(_places[node]):
			_outer_ends[node] = true
	for node: int in _outer_ends:
		var segment: RoadSegment = _roads_at[node][0]
		_follow(segment, segment.end_node == node, 0.0)
	_collect(bounds.grow(-_INNER))


func _register(segment: RoadSegment, node: int, place: Vector3) -> void:
	if not _roads_at.has(node):
		_roads_at[node] = []
		_places[node] = Vector2(place.x, place.z)
	_roads_at[node].append(segment)


## Behält nur Sperren, auf die man aus dem Inneren zufahren kann.
func _collect(inside: Rect2) -> void:
	var waiting: Array[int] = []
	var seen: Dictionary[int, bool] = {}
	for node: int in _places:
		if inside.has_point(_places[node]):
			waiting.append(node)
			seen[node] = true
	while not waiting.is_empty():
		var node: int = waiting.pop_back()
		if _outer_ends.has(node):
			open_ends += 1
		for segment: RoadSegment in _roads_at[node]:
			if _closures.has(segment):
				if _inner_ends[segment] == node:
					points.append(_closures[segment])
					closed[segment] = true
				continue
			var next: int = segment.end_node if segment.start_node == node else segment.start_node
			if not seen.has(next):
				seen[next] = true
				waiting.append(next)


## Läuft von einem Ende des Abschnitts nach innen und sperrt ihn oder, was danach kommt.
## [param travelled] ist die Strecke, die seit dem Straßenende schon zurückliegt.
func _follow(segment: RoadSegment, from_end: bool, travelled: float) -> void:
	if _followed.has(segment):
		return
	_followed[segment] = true
	var inner: int = segment.start_node if from_end else segment.end_node
	var others: Array[RoadSegment] = _continuations(segment, inner)
	# Was mit keiner Straße im Spielgebiet verbunden ist, erreicht auch niemand.
	if others.is_empty():
		return
	var length: float = segment.length()
	var wanted: float = (_MOTORWAY_DISTANCE if _is_motorway(segment) else _DISTANCE) - travelled
	var is_junction: bool = others.size() > 1
	var is_access: bool = segment.road_class == WorldTypes.RoadClass.SERVICE
	var behind: float = _BEHIND_ACCESS if is_access else _BEHIND_JUNCTION
	var inner_trim: float = segment.start_trim if from_end else segment.end_trim
	var latest: float = length - (maxf(behind, inner_trim + _CLEAR) if is_junction else 0.0)
	var earliest: float = maxf(_LEAST - travelled, (segment.end_trim if from_end else segment.start_trim) + _CLEAR)
	if (is_junction and latest < earliest) or (not is_junction and wanted > length):
		for other: RoadSegment in others:
			_follow(other, other.end_node == inner, travelled + length)
		return
	_close(segment, from_end, maxf(minf(wanted, latest), earliest))


## Straßen, die am Knoten [param node] weiterführen. Betriebszufahrten der Autobahn zählen nicht.
func _continuations(segment: RoadSegment, node: int) -> Array[RoadSegment]:
	var result: Array[RoadSegment] = []
	for other: RoadSegment in _roads_at[node]:
		var is_access: bool = (
			segment.road_class == WorldTypes.RoadClass.MOTORWAY
			and other.road_class == WorldTypes.RoadClass.SERVICE
		)
		if other != segment and not is_access:
			result.append(other)
	return result


static func _is_motorway(segment: RoadSegment) -> bool:
	return segment.road_class <= WorldTypes.RoadClass.LINK


func _close(segment: RoadSegment, from_end: bool, distance: float) -> void:
	var line: PackedVector3Array = segment.points.duplicate()
	if from_end:
		line.reverse()
	var rest: float = distance
	for index: int in range(1, line.size()):
		var step: float = line[index].distance_to(line[index - 1])
		if rest <= step or index == line.size() - 1:
			var point: WorldPoint = WorldPoint.new()
			point.kind = WorldTypes.PointKind.CLOSURE
			point.position = line[index - 1].lerp(line[index], clampf(rest / maxf(step, 0.001), 0.0, 1.0))
			var inward: Vector3 = line[index] - line[index - 1]
			point.facing = Vector2(inward.x, inward.z).normalized()
			_closures[segment] = point
			_inner_ends[segment] = segment.start_node if from_end else segment.end_node
			return
		rest -= step
