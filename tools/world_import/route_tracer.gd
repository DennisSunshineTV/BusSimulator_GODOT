class_name RouteTracer
extends RefCounted
## Überträgt die Wege einer Buslinie aus OSM auf die Straßenabschnitte der Spielwelt.

## So weit darf ein Weg neben der ausgerundeten Straße liegen.
const _REACH: float = 5.0

var _extract: OsmExtract
var _bounds: Rect2
var _segments: Array[RoadSegment]
var _edges: EdgeIndex = EdgeIndex.new()


func _init(extract: OsmExtract, bounds: Rect2, segments: Array[RoadSegment]) -> void:
	_extract = extract
	_bounds = bounds
	_segments = segments
	for number: int in segments.size():
		if not segments[number].is_drivable():
			continue
		var points: PackedVector3Array = segments[number].points
		for index: int in range(1, points.size()):
			_edges.add(
				Vector2(points[index - 1].x, points[index - 1].z),
				Vector2(points[index].x, points[index].z), number
			)


## Trägt Abschnitte und Fahrtrichtungen in Reihenfolge der Fahrt ein.
func trace(relation: OsmExtract.Relation, route: BusRoute) -> void:
	for chain: PackedInt64Array in _chains(relation):
		for index: int in range(1, chain.size()):
			if not _extract.positions.has(chain[index - 1]) or not _extract.positions.has(chain[index]):
				continue
			_follow(route, _extract.positions[chain[index - 1]], _extract.positions[chain[index]])


## Behält nur das längste Stück ohne Lücke: Manche Linie verlässt das Gebiet und kommt wieder.
func keep_longest_run(route: BusRoute, closed: Dictionary[RoadSegment, bool]) -> void:
	var best: Vector2i = Vector2i.ZERO
	var most: float = 0.0
	var from: int = 0
	var length: float = 0.0
	for number: int in route.segments.size():
		var segment: RoadSegment = _segments[route.segments[number]]
		if closed.has(segment):
			from = number + 1
			length = 0.0
			continue
		if number > from and _node(route, number - 1, true) != _node(route, number, false):
			from = number
			length = 0.0
		length += segment.length()
		if length > most:
			most = length
			best = Vector2i(from, number + 1)
	route.segments = route.segments.slice(best.x, best.y)
	route.forwards = route.forwards.slice(best.x, best.y)


## Knoten am Anfang oder Ende eines Abschnitts in Fahrtrichtung.
func _node(route: BusRoute, number: int, at_end: bool) -> int:
	var segment: RoadSegment = _segments[route.segments[number]]
	return segment.end_node if at_end == (route.forwards[number] == 1) else segment.start_node


## Ob die Linie dicht an einer Haltestelle vorbeifährt.
func passes(route: BusRoute, place: Vector2) -> bool:
	const BESIDE: float = 10.0
	for edge: int in _edges.near(place, BESIDE):
		if _edges.owners[edge] in route.segments and Geometry2D.get_closest_point_to_segment(
			place, _edges.starts[edge], _edges.ends[edge]
		).distance_to(place) < BESIDE:
			return true
	return false


func _follow(route: BusRoute, from: Vector2, to: Vector2) -> void:
	const STEP: float = 6.0
	var steps: int = maxi(1, ceili(from.distance_to(to) / STEP))
	for step: int in steps:
		var place: Vector2 = from.lerp(to, (step + 0.5) / steps)
		if not _bounds.has_point(place):
			continue
		var found: Vector2i = _segment_at(place, (to - from).normalized())
		if found.x < 0:
			continue
		var last: int = route.segments.size() - 1
		if last >= 0 and route.segments[last] == found.x and route.forwards[last] == found.y:
			continue
		route.segments.append(found.x)
		route.forwards.append(found.y)


## Nächster Abschnitt gleicher Richtung: (Nummer, 1 = in Richtung seiner Punkte) oder (-1, 0).
func _segment_at(place: Vector2, travel: Vector2) -> Vector2i:
	var best: float = _REACH
	var result: Vector2i = Vector2i(-1, 0)
	for edge: int in _edges.near(place, _REACH):
		var a: Vector2 = _edges.starts[edge]
		var b: Vector2 = _edges.ends[edge]
		var along: float = (b - a).normalized().dot(travel)
		if absf(along) < 0.8:
			continue
		var number: int = _edges.owners[edge]
		if _segments[number].oneway and along < 0.0:
			continue
		var distance: float = Geometry2D.get_closest_point_to_segment(place, a, b).distance_to(place)
		if distance < best:
			best = distance
			result = Vector2i(number, 1 if along > 0.0 else 0)
	return result


## Zusammenhängende Knotenfolgen in Fahrtrichtung. Die Wege einer Linie sind geordnet, aber
## nicht ausgerichtet; Kreisverkehre werden nur vom Einfahrt- zum Ausfahrtknoten durchfahren.
func _chains(relation: OsmExtract.Relation) -> Array[PackedInt64Array]:
	var chains: Array[PackedInt64Array] = []
	var ways: Array[OsmExtract.Way] = []
	for member: Array in relation.members:
		var id: int = member[1]
		var role: String = member[2]
		if member[0] == "way" and role in ["", "forward", "backward"]:
			ways.append(_extract.ways.get(id))
	var chain: PackedInt64Array = []
	for number: int in ways.size():
		var way: OsmExtract.Way = ways[number]
		if way == null:
			if chain.size() > 1:
				chains.append(chain)
			chain = []
			continue
		var next: OsmExtract.Way = ways[number + 1] if number + 1 < ways.size() else null
		var part: PackedInt64Array = _oriented(way, chain[-1] if not chain.is_empty() else -1, next)
		if not chain.is_empty() and chain[-1] != part[0]:
			chains.append(chain)
			chain = []
		chain.append_array(part if chain.is_empty() else part.slice(1))
	if chain.size() > 1:
		chains.append(chain)
	return chains


func _oriented(way: OsmExtract.Way, entry: int, next: OsmExtract.Way) -> PackedInt64Array:
	var nodes: PackedInt64Array = way.nodes.duplicate()
	if way.is_closed():
		return _round(nodes, entry, next)
	if entry >= 0:
		if nodes[-1] == entry:
			nodes.reverse()
	elif next != null and (nodes[0] in next.nodes) and not (nodes[-1] in next.nodes):
		nodes.reverse()
	return nodes


static func _round(nodes: PackedInt64Array, entry: int, next: OsmExtract.Way) -> PackedInt64Array:
	var ring: PackedInt64Array = nodes.slice(0, nodes.size() - 1)
	var first: int = maxi(ring.find(entry), 0)
	var result: PackedInt64Array = [ring[first]]
	for step: int in range(1, ring.size() + 1):
		var node: int = ring[(first + step) % ring.size()]
		result.append(node)
		if next != null and (node == next.nodes[0] or node == next.nodes[-1]):
			break
	return result
