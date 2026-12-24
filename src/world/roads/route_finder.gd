class_name RouteFinder
extends RefCounted
## Schnellster Weg über das Straßennetz als Linie in der rechten Fahrspur.


class Link:
	extends RefCounted
	var segment: int
	var to: int
	var is_forward: bool
	var cost: float


const _STEP: float = 2.0
## Schmalere Straßen werden mittig befahren.
const _NARROW: float = 4.4
const _LANE_SHARE: float = 0.25
const _SERVICE_PENALTY: float = 4.0

var _index: WorldIndex
var _links: Dictionary[int, Array] = {}


func _init(index: WorldIndex) -> void:
	_index = index
	for number: int in index.geometries.size():
		var segment: RoadSegment = index.geometries[number].segment
		if not segment.is_drivable():
			continue
		_add_link(number, segment, true)
		if not segment.oneway:
			_add_link(number, segment, false)


func _add_link(number: int, segment: RoadSegment, is_forward: bool) -> void:
	var link: Link = Link.new()
	link.segment = number
	link.is_forward = is_forward
	link.to = segment.end_node if is_forward else segment.start_node
	link.cost = segment.length() / maxf(segment.speed_limit, 10.0)
	if segment.road_class == WorldTypes.RoadClass.SERVICE:
		link.cost *= _SERVICE_PENALTY
	var from: int = segment.start_node if is_forward else segment.end_node
	if not _links.has(from):
		_links[from] = []
	_links[from].append(link)


## Weg vom Punkt [param from] in Richtung [param travel] bis zum Punkt [param to].
## Leer, wenn keine Verbindung besteht.
func find(from: Vector2, travel: Vector2, to: Vector2) -> PackedVector3Array:
	var start: RoadSpot = _index.road_spot(from, 20.0)
	var goal: RoadSpot = _index.road_spot(to, 20.0)
	if start == null or goal == null:
		return []
	var heading: Vector3 = start.heading()
	var is_forward: bool = Vector2(heading.x, heading.z).dot(travel) >= 0.0
	var first: RoadSegment = start.geometry.segment
	var links: Array[Link] = _shortest(
		first.end_node if is_forward else first.start_node, _index.geometries.find(goal.geometry)
	)
	if links.is_empty():
		return []
	var path: PackedVector3Array = []
	var length: float = start.geometry.length()
	_append_lane(
		path, start.geometry, is_forward, start.distance if is_forward else length - start.distance,
		length
	)
	for link: Link in links:
		var geometry: RoadGeometry = _index.geometries[link.segment]
		var until: float = geometry.length()
		if geometry == goal.geometry:
			until = goal.distance if link.is_forward else until - goal.distance
		_append_lane(path, geometry, link.is_forward, 0.0, until)
	return path


func _shortest(from: int, goal_segment: int) -> Array[Link]:
	var costs: Dictionary[int, float] = {from: 0.0}
	var arrivals: Dictionary[int, Link] = {}
	var origins: Dictionary[int, int] = {}
	var open: Dictionary[int, float] = {from: 0.0}
	while not open.is_empty():
		var node: int = -1
		for candidate: int in open:
			if node < 0 or open[candidate] < open[node]:
				node = candidate
		open.erase(node)
		for link: Link in _links.get(node, []):
			if link.segment == goal_segment:
				return _trace(node, link, arrivals, origins)
			var cost: float = costs[node] + link.cost
			if cost < costs.get(link.to, INF):
				costs[link.to] = cost
				arrivals[link.to] = link
				origins[link.to] = node
				open[link.to] = cost
	return []


static func _trace(
	from: int, last: Link, arrivals: Dictionary[int, Link], origins: Dictionary[int, int]
) -> Array[Link]:
	var result: Array[Link] = [last]
	var node: int = from
	while arrivals.has(node):
		result.append(arrivals[node])
		node = origins[node]
	result.reverse()
	return result


static func _append_lane(
	path: PackedVector3Array, geometry: RoadGeometry, is_forward: bool, from: float, to: float
) -> void:
	var width: float = geometry.segment.width
	var side: float = 0.0 if width < _NARROW or geometry.segment.oneway else width * _LANE_SHARE
	var length: float = geometry.length()
	var steps: int = maxi(1, ceili((to - from) / _STEP))
	for step: int in steps + 1:
		var travelled: float = lerpf(from, to, step / float(steps))
		if is_forward:
			path.append(geometry.sample(travelled, side))
		else:
			path.append(geometry.sample(length - travelled, -side))
