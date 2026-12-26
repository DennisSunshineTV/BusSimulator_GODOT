class_name SurroundingsRoads
extends RefCounted
## Verlauf der Hauptstraßen im Umland. Sie setzen an den Straßen der Spielwelt an; die Fahrbahnen
## baut [SurroundingsRoadMesher].


## Straßenzug aus Wegen mit gleichen Eigenschaften.
class Course:
	extends RefCounted
	var segment: RoadSegment
	var points: PackedVector2Array = []
	## 1, wo vom Punkt zum nächsten eine Brücke führt.
	var bridges: PackedByteArray = []
	## Straßenenden der Spielwelt am Anfang und Ende, sonst leer.
	var start: Gate
	var end: Gate
	var _starts_at_edge: bool = false
	var _ends_at_edge: bool = false


## Ein Ende einer Straße der Spielwelt an deren Rand.
class Gate:
	extends RefCounted
	var place: Vector3
	var road_class: WorldTypes.RoadClass


## Kleinere Straßen enden hier; Autobahnen reichen bis zum Horizont.
const _REACH: float = SurroundingsRelief.FOREST_REACH
const _GATE_REACH: float = 45.0

var courses: Array[Course] = []

var _extract: OsmExtract
var _gates: Array[Gate] = []


func _init(extract: OsmExtract, world: WorldData) -> void:
	_extract = extract
	var bounds: Rect2 = world.bounds()
	var uses: Dictionary[int, int] = {}
	for road: RoadSegment in world.roads:
		for node: int in [road.start_node, road.end_node] as Array[int]:
			uses[node] = uses.get(node, 0) + 1
	for road: RoadSegment in world.roads:
		_find_gate(road, road.start_node, road.points[0], uses, bounds)
		_find_gate(road, road.end_node, road.points[-1], uses, bounds)
	for chain: Course in _chain_ways():
		_cut(chain, bounds)
	for course: Course in courses:
		_subdivide(course)
		if course._starts_at_edge:
			course.start = _gate_at(course.points[0], course.segment.road_class)
			_swing(course, course.start, 0, 1)
		if course._ends_at_edge:
			course.end = _gate_at(course.points[-1], course.segment.road_class)
			_swing(course, course.end, course.points.size() - 1, -1)
	_serve_idle_gates()


## Tore sind Straßenenden am Rand, an denen in der Spielwelt nichts mehr anschließt.
func _find_gate(
	road: RoadSegment, node: int, place: Vector3, uses: Dictionary[int, int], bounds: Rect2
) -> void:
	const MARGIN: float = 4.0
	if uses[node] > 1 or bounds.grow(-MARGIN).has_point(Vector2(place.x, place.z)):
		return
	var gate: Gate = Gate.new()
	gate.place = place
	gate.road_class = road.road_class
	_gates.append(gate)


func _gate_at(place: Vector2, road_class: WorldTypes.RoadClass) -> Gate:
	var best: Gate = null
	var nearest: float = _GATE_REACH
	for gate: Gate in _gates:
		var away: float = place.distance_to(Vector2(gate.place.x, gate.place.z))
		if gate.road_class == road_class and away < nearest:
			nearest = away
			best = gate
	return best


## Laufen am Rand mehrere Straßen zusammen, setzt der Weg im Umland nur an einer davon an. Die
## übrigen erhalten ein eigenes Stück bis zu ihm.
func _serve_idle_gates() -> void:
	const TOUCHING: float = 0.5
	for gate: Gate in _gates:
		if gate.road_class > WorldTypes.RoadClass.MAIN:
			continue
		var place: Vector2 = Vector2(gate.place.x, gate.place.z)
		var nearest: float = _GATE_REACH
		var joined: Course = null
		var target: Vector2 = Vector2.ZERO
		for course: Course in courses:
			for index: int in range(1, course.points.size()):
				var foot: Vector2 = Geometry2D.get_closest_point_to_segment(
					place, course.points[index - 1], course.points[index]
				)
				if foot.distance_to(place) < nearest:
					nearest = foot.distance_to(place)
					joined = course
					target = foot
		if joined == null or nearest < TOUCHING:
			continue
		var link: Course = Course.new()
		link.segment = joined.segment
		link.points = [place, target]
		link.bridges = [0, 0]
		link.start = gate
		courses.append(link)


## Verbindet Wege, die ohne Abzweig ineinander übergehen und gleich aussehen.
func _chain_ways() -> Array[Course]:
	var groups: Dictionary[String, Array] = {}
	var segments: Dictionary[int, RoadSegment] = {}
	for way: OsmExtract.Way in _extract.ways.values():
		if not RoadAttributes.is_road(way) or way.nodes.size() < 2:
			continue
		var segment: RoadSegment = RoadAttributes.create_segment(way)
		if segment.tunnel:
			continue
		segments[way.id] = segment
		var key: String = "%d|%.1f|%s|%s" % [segment.road_class, segment.width, segment.oneway, segment.ref]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(way)
	var result: Array[Course] = []
	for group: Array in groups.values():
		result.append_array(_chain_group(group, segments))
	return result


func _chain_group(group: Array, segments: Dictionary[int, RoadSegment]) -> Array[Course]:
	var ends: Dictionary[int, Array] = {}
	for way: OsmExtract.Way in group:
		for node: int in [way.nodes[0], way.nodes[-1]] as Array[int]:
			if not ends.has(node):
				ends[node] = []
			ends[node].append(way)
	var result: Array[Course] = []
	var used: Dictionary[int, bool] = {}
	for first: OsmExtract.Way in group:
		if used.has(first.id):
			continue
		used[first.id] = true
		var ways: Array[OsmExtract.Way] = [first]
		var turned: Array[bool] = [false]
		for is_backward: bool in [false, true] as Array[bool]:
			var node: int = first.nodes[0] if is_backward else first.nodes[-1]
			while ends[node].size() == 2:
				var next: OsmExtract.Way = ends[node][0]
				if used.has(next.id):
					next = ends[node][1]
				if used.has(next.id):
					break
				used[next.id] = true
				# Beim Weiterlaufen beginnt der nächste Weg am gemeinsamen Knoten, rückwärts endet er dort.
				var is_turned: bool = next.nodes[0 if is_backward else -1] == node
				node = next.nodes[-1 if (next.nodes[0] == node) else 0]
				if is_backward:
					ways.push_front(next)
					turned.push_front(is_turned)
				else:
					ways.append(next)
					turned.append(is_turned)
		result.append(_join(ways, turned, segments))
	return result


func _join(
	ways: Array[OsmExtract.Way], turned: Array[bool], segments: Dictionary[int, RoadSegment]
) -> Course:
	var course: Course = Course.new()
	course.segment = segments[ways[0].id]
	for index: int in ways.size():
		var line: PackedVector2Array = _extract.line_of(ways[index])
		if turned[index]:
			line.reverse()
		var is_bridge: bool = segments[ways[index].id].bridge
		for number: int in line.size():
			if number == 0 and not course.points.is_empty():
				continue
			course.points.append(line[number])
			course.bridges.append(0)
			if number > 0 and is_bridge:
				course.bridges[-2] = 1
	return course


## Behält nur, was außerhalb des Spielgebiets und in Sichtweite liegt.
func _cut(chain: Course, bounds: Rect2) -> void:
	var limit: Rect2 = bounds.grow(_REACH)
	if chain.segment.road_class == WorldTypes.RoadClass.MOTORWAY:
		limit = SurroundingsRelief.area_around(bounds).grow(-100.0)
	var part: Course = null
	for index: int in chain.points.size() - 1:
		var a: Vector2 = chain.points[index]
		var b: Vector2 = chain.points[index + 1]
		var is_outside: bool = not (bounds.has_point(a) and bounds.has_point(b))
		var is_near: bool = limit.has_point(a) and limit.has_point(b)
		if not is_outside or not is_near:
			part = null
			continue
		if part == null:
			part = Course.new()
			part.segment = chain.segment
			courses.append(part)
			part.points.append(a)
			part.bridges.append(0)
		part.bridges[-1] = chain.bridges[index]
		if bounds.has_point(b):
			# Der Weg läuft in das Spielgebiet hinein.
			part.points.append(_edge_between(b, a, bounds))
			part.bridges.append(0)
			part._ends_at_edge = true
			part = null
			continue
		if bounds.has_point(a):
			part.points[-1] = _edge_between(a, b, bounds)
			part._starts_at_edge = true
		part.points.append(b)
		part.bridges.append(0)


static func _subdivide(course: Course) -> void:
	const SPACING: float = 20.0
	var places: PackedVector2Array = []
	var flags: PackedByteArray = []
	for index: int in course.points.size() - 1:
		var steps: int = maxi(1, ceili(course.points[index].distance_to(course.points[index + 1]) / SPACING))
		for step: int in steps:
			places.append(course.points[index].lerp(course.points[index + 1], step / float(steps)))
			flags.append(course.bridges[index])
	places.append(course.points[-1])
	flags.append(0)
	course.points = places
	course.bridges = flags


## Führt einen Straßenzug von seinem Ende [param first] an auf das Straßenende der Spielwelt zu,
## das quer zur Fahrt etwas versetzt liegen kann.
static func _swing(course: Course, gate: Gate, first: int, step: int) -> void:
	const LENGTH: float = 160.0
	const OVERLAP: float = 0.6
	const LEAST_GAP: float = 4.0
	if gate == null:
		return
	var line: PackedVector2Array = course.points
	var target: Vector2 = Vector2(gate.place.x, gate.place.z)
	var ahead: Vector2 = (line[first + step] - line[first]).normalized()
	var offset: Vector2 = target - line[first]
	offset -= ahead * offset.dot(ahead)
	var away: float = 0.0
	var before: Vector2 = line[first]
	for number: int in line.size():
		var index: int = first + step * number
		var place: Vector2 = line[index]
		away += place.distance_to(before)
		before = place
		line[index] = place + offset * (1.0 - smoothstep(0.0, LENGTH, away))
	line[first] = target - ahead * OVERLAP
	# Das Straßenende liegt ein paar Meter hinter dem Rand, der nächste Punkt gehört dahinter.
	if line.size() > 2 and (line[first + step] - target).dot(ahead) < LEAST_GAP:
		line.remove_at(first + step)
		course.bridges.remove_at(first + step)
	course.points = line


static func _edge_between(inside: Vector2, outside: Vector2, bounds: Rect2) -> Vector2:
	var share: float = 1.0
	var step: Vector2 = outside - inside
	for axis: int in 2:
		if outside[axis] < bounds.position[axis]:
			share = minf(share, (bounds.position[axis] - inside[axis]) / step[axis])
		elif outside[axis] > bounds.end[axis]:
			share = minf(share, (bounds.end[axis] - inside[axis]) / step[axis])
	return inside + step * share


## Wald und Gebüsch weichen vor der Fahrbahn zurück.
func clear_forest(ground: GroundBuilder) -> void:
	const BESIDE: float = 10.0
	var kinds: PackedByteArray = ground.ground
	var clear: Callable = func(cell: int, _distance: float, _along: float) -> void:
		if kinds[cell] == WorldTypes.Ground.FOREST:
			kinds[cell] = WorldTypes.Ground.MEADOW
	for course: Course in courses:
		for index: int in range(1, course.points.size()):
			if course.bridges[index - 1] == 0:
				ground.raster.visit_near_line(
					course.points[index - 1], course.points[index], course.segment.width * 0.5 + BESIDE, clear
				)
	ground.ground = kinds


## Hält Bäume von den Fahrbahnen fern.
func occupy(ground: GroundBuilder) -> void:
	const BESIDE: float = 4.0
	var kinds: PackedByteArray = ground.ground
	var mark: Callable = func(cell: int, _distance: float, _along: float) -> void:
		kinds[cell] = kinds[cell] | WorldData.OCCUPIED_BIT
	for course: Course in courses:
		for index: int in range(1, course.points.size()):
			ground.raster.visit_near_line(
				course.points[index - 1], course.points[index], course.segment.width * 0.5 + BESIDE, mark
			)
	ground.ground = kinds


## Gleicht das Gelände dort an, wo eine Straße das Spielgebiet verlässt.
func embed(relief: SurroundingsRelief) -> void:
	for course: Course in courses:
		if course.start != null:
			relief.embed_road(course.points, course.start.place.y)
		if course.end != null:
			var backward: PackedVector2Array = course.points.duplicate()
			backward.reverse()
			relief.embed_road(backward, course.end.place.y)
