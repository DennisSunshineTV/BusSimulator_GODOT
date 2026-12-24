class_name RoadMesher
extends RefCounted
## Baut Fahrbahnen, Straßenränder und Brücken einer Kachel.

const NO_YIELD: float = 1000.0
## Wege liegen minimal tiefer als Straßen, damit Einmündungen nicht flimmern.
const _CLASS_DROP: float = 0.004
## So weit neben Fahrbahn oder Gehweg wird nach einem Hof gesucht.
const YARD_PROBE: float = 0.4

var _index: WorldIndex
var _target: RoadSurfaces
var _kerbs: KerbPlan
var _roadside: RoadsideMesher
var _bridges: BridgeMesher


static func build(world: WorldData, index: WorldIndex, tile: Vector2i) -> RoadSurfaces:
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	var mesher: RoadMesher = RoadMesher.new()
	mesher._index = index
	mesher._target = RoadSurfaces.new(Vector3(corner.x, 0.0, corner.y))
	mesher._kerbs = index.kerb_plan(tile)
	mesher._roadside = RoadsideMesher.new(world, mesher._target)
	mesher._bridges = BridgeMesher.new(world, index, mesher._target)
	for part: Vector3i in WorldIndex.items(index.roads, tile):
		mesher._add_road(part.x, part.y, part.z)
	var crossroads: JunctionMesher = JunctionMesher.new(index, mesher._target, mesher._roadside)
	for junction: RoadJunction in WorldIndex.items(index.junctions, tile):
		crossroads.add(junction)
	return mesher._target


func _add_road(number: int, from: int, to: int) -> void:
	var geometry: RoadGeometry = _index.geometries[number]
	var segment: RoadSegment = geometry.segment
	var drop: float = -_CLASS_DROP * segment.road_class
	var target: SurfaceBuilder = _target.road(segment.surface)
	var style: float = RoadMarkings.of_road(geometry)
	var total: float = geometry.length()
	var first: int = target.vertices.size()
	var rows: int = to - from
	if from == 0 and not segment.start_mouth.is_empty():
		_add_mouth_row(target, geometry, false)
		rows += 1
	# Drei Punkte je Querschnitt; die Mitte hält Texturkoordinaten genau.
	for index: int in range(from, to + 1):
		var center: Vector3 = geometry.points[index] - _target.origin + Vector3(0.0, drop, 0.0)
		var along: float = geometry.distances[index]
		var look: Color = _look_at(geometry, index)
		var half: float = geometry.halves[index]
		var inner: Vector2 = RoadLanes.inner_lines(segment, half)
		for side: float in [-half, 0.0, half] as Array[float]:
			target.add_vertex(
				center + geometry.sides[index] * side, geometry.ups[index], Vector2(side, along), look
			)
			target.add_custom(Vector4(
				half, style,
				along if segment.yields_at_start else NO_YIELD,
				total - along if segment.yields_at_end else NO_YIELD
			))
			target.add_second_uv(inner)
	if to == geometry.points.size() - 1 and not segment.end_mouth.is_empty():
		_add_mouth_row(target, geometry, true)
		rows += 1
	for row: int in rows:
		var near: int = first + row * 3
		for lane: int in 2:
			target.add_triangle(near + 3 + lane, near + 4 + lane, near + 1 + lane)
			target.add_triangle(near + 3 + lane, near + 1 + lane, near + lane)
	if segment.bridge:
		_bridges.add(geometry, from, to)
	else:
		for is_right: bool in [false, true] as Array[bool]:
			_add_edges(number, from, to, is_right)


## Querschnitt, an dem ein Weg auf den Straßenrand trifft.
func _add_mouth_row(target: SurfaceBuilder, geometry: RoadGeometry, at_end: bool) -> void:
	var mouth: PackedVector3Array = geometry.segment.end_mouth if at_end else geometry.segment.start_mouth
	var index: int = geometry.points.size() - 1 if at_end else 0
	var half: float = geometry.halves[index]
	var look: Color = _look_at(geometry, index)
	for corner: int in 3:
		var place: Vector3 = mouth[0].lerp(mouth[1], corner * 0.5)
		var side: float = half * (corner - 1)
		var gap: float = place.distance_to(geometry.points[index] + geometry.sides[index] * side)
		var along: float = geometry.distances[index] + (gap if at_end else -gap)
		target.add_vertex(place - _target.origin, geometry.ups[index], Vector2(side, along), look)
		target.add_custom(Vector4(half, RoadMarkings.Style.NONE, NO_YIELD, NO_YIELD))


## Randstaub links (r) und rechts (g), Alter (b) und Zufallsbasis (a). Wo ein Hof anschließt,
## wird der Staub weggefahren.
func _look_at(geometry: RoadGeometry, index: int) -> Color:
	var look: Color = Color(1.0, 1.0, geometry.character.age, geometry.character.variation)
	for side: int in 2:
		var reach: float = (geometry.halves[index] + YARD_PROBE) * (side * 2 - 1)
		if _is_at_yard(geometry.points[index], geometry.sides[index] * reach):
			look[side] = 0.0
	return look


func _is_at_yard(point: Vector3, away: Vector3) -> bool:
	return _index.yard_at(Vector2(point.x + away.x, point.z + away.z)) != null


## Ein Straßenrand, an Haltestellen in mehrere Stücke geteilt.
func _add_edges(number: int, from: int, to: int, is_right: bool) -> void:
	var geometry: RoadGeometry = _index.geometries[number]
	var start: float = geometry.distances[from]
	var end: float = geometry.distances[to]
	var last: float = geometry.length()
	var walk: float = geometry.segment.sidewalk_right if is_right else geometry.segment.sidewalk_left
	var at: float = start
	var stops: Array[KerbPlan.Span] = []
	if geometry.segment.is_drivable():
		for span: KerbPlan.Span in _kerbs.spans(number, is_right):
			if span.platform != null and span.to + KerbPlan.SLOPE > start and span.from - KerbPlan.SLOPE < end:
				stops.append(span)
	stops.sort_custom(func(a: KerbPlan.Span, b: KerbPlan.Span) -> bool: return a.from < b.from)
	for stop: KerbPlan.Span in stops:
		var near: float = maxf(stop.from - KerbPlan.SLOPE, at)
		var far: float = minf(stop.to + KerbPlan.SLOPE, end)
		if far <= near:
			continue
		if near > at:
			_add_edge(number, at, near, is_right, walk, null)
		var edge: RoadEdge = _add_edge(number, near, far, is_right, stop.platform.width, stop)
		if stop.platform.is_widened:
			_roadside.add_end(edge, false)
			_roadside.add_end(edge, true)
		at = far
	if at < end:
		var rest: RoadEdge = _add_edge(number, at, end, is_right, walk, null)
		if is_equal_approx(end, last):
			_roadside.add_end(rest, true)
	if from == 0:
		# Nur die Stirnfläche; das Stück selbst steht schon.
		_roadside.add_end(_edge_of(number, start, minf(start + 0.5, end), is_right, walk, null), false)


func _add_edge(
	number: int, from: float, to: float, is_right: bool, walk: float, stop: KerbPlan.Span
) -> RoadEdge:
	var edge: RoadEdge = _edge_of(number, from, to, is_right, walk, stop)
	_roadside.add(edge)
	return edge


func _edge_of(
	number: int, from: float, to: float, is_right: bool, walk: float, stop: KerbPlan.Span
) -> RoadEdge:
	var geometry: RoadGeometry = _index.geometries[number]
	var side: float = 1.0 if is_right else -1.0
	var edge: RoadEdge = RoadEdge.new()
	edge.character = geometry.character
	edge.is_mirrored = not is_right
	edge.verge = RoadsideMesher.VERGE if geometry.segment.is_drivable() else RoadsideMesher.PATH_VERGE
	if stop != null:
		edge.is_platform = true
		if stop.platform.door > from and stop.platform.door < to:
			edge.door = stop.platform.door
	for distance: float in _sections(geometry, from, to, walk, _kerbs.cuts(number, is_right)):
		var across: Vector3 = geometry.across(distance) * side
		edge.line.append(geometry.sample(distance, geometry.half_at(distance) * side))
		edge.outward.append(across)
		edge.sidewalks.append(walk)
		edge.along.append(distance)
		edge.kerbs.append(_kerbs.height_at(number, is_right, distance) if walk > 0.0 else 1.0)
		edge.joined.append(int(_is_at_yard(edge.line[-1], across * (walk + YARD_PROBE))))
	if from <= 0.0 and not geometry.segment.start_mouth.is_empty():
		_extend_to_mouth(edge, geometry.segment.start_mouth[int(is_right)], false)
	if to >= geometry.length() and not geometry.segment.end_mouth.is_empty():
		_extend_to_mouth(edge, geometry.segment.end_mouth[int(is_right)], true)
	edge.untangle()
	return edge


## Die Böschung eines Wegs begleitet auch seine Mündung.
static func _extend_to_mouth(edge: RoadEdge, place: Vector3, at_end: bool) -> void:
	var near: int = edge.line.size() - 1 if at_end else 0
	var at: int = edge.line.size() if at_end else 0
	var gap: float = edge.line[near].distance_to(place)
	edge.along.insert(at, edge.along[near] + (gap if at_end else -gap))
	edge.line.insert(at, place)
	edge.outward.insert(at, edge.outward[near])
	edge.sidewalks.insert(at, edge.sidewalks[near])
	edge.kerbs.insert(at, edge.kerbs[near])
	edge.joined.insert(at, edge.joined[near])


## Querschnitte zwischen zwei Stellen: die der Straße und zusätzliche an Absenkungen.
static func _sections(
	geometry: RoadGeometry, from: float, to: float, walk: float, cuts: PackedFloat32Array
) -> PackedFloat32Array:
	const LEAST_STEP: float = 0.05
	var wanted: PackedFloat32Array = [from, to]
	for distance: float in geometry.distances:
		if distance > from + LEAST_STEP and distance < to - LEAST_STEP:
			wanted.append(distance)
	if walk > 0.0:
		for cut: float in cuts:
			if cut > from + LEAST_STEP and cut < to - LEAST_STEP:
				wanted.append(cut)
	wanted.sort()
	var result: PackedFloat32Array = [from]
	for distance: float in wanted:
		if distance > result[-1] + LEAST_STEP:
			result.append(distance)
	if result.size() == 1:
		result.append(to)
	result[-1] = to
	return result
