class_name RoadNetworkBuilder
extends RefCounted
## Baut aus OSM-Wegen ein Straßennetz: Abschnitte zwischen Knoten, weiche Kurven,
## glatte Höhenprofile und lichte Höhen an Brücken.


class Piece:
	extends RefCounted
	var segment: RoadSegment
	var key: String
	var nodes: PackedInt64Array
	var layer: int
	var samples: PackedInt32Array


class Crossing:
	extends RefCounted
	var upper: PackedInt32Array
	var lower: PackedInt32Array
	var clearance: float


const _CURVE_SPACING: float = 3.0
const _STRAIGHT_SPACING: float = 6.0
## Ab diesem Knick gilt ein Punkt als Ecke und wird nicht ausgerundet.
const _CORNER_ANGLE: float = deg_to_rad(55.0)
const _SMOOTHING_PASSES: int = 120
const _CROSSING_ROUNDS: int = 10
## Durchfahrtshöhe plus Überbau der Brücke.
const _ROAD_CLEARANCE: float = 5.7
const _PATH_CLEARANCE: float = 4.0
const _RAMP_PER_METER: float = 30.0
const _GRADIENT_PASSES: int = 250
const _MAX_GRADIENTS: Dictionary[WorldTypes.RoadClass, float] = {
	WorldTypes.RoadClass.MOTORWAY: 0.06,
	WorldTypes.RoadClass.LINK: 0.08,
	WorldTypes.RoadClass.MAIN: 0.1,
	WorldTypes.RoadClass.MINOR: 0.12,
	WorldTypes.RoadClass.LOCAL: 0.17,
	WorldTypes.RoadClass.LIVING: 0.17,
}

var segments: Array[RoadSegment] = []
## Straßenabschnitte, die nicht in [member segments] landen, gibt es nicht; der
## Index eines Knotens verweist auf [member node_positions].
var node_positions: PackedVector3Array = []
var node_osm_ids: PackedInt64Array = []

var _extract: OsmExtract
var _elevation: ElevationModel
var _bounds: Rect2
var _pieces: Array[Piece] = []
var _next_virtual_node: int = -1
var _positions: PackedVector2Array = []
var _heights: PackedFloat32Array = []
var _targets: PackedFloat32Array = []
var _pulls: PackedFloat32Array = []
var _neighbors: Array[PackedInt32Array] = []
var _node_samples: Dictionary[int, int] = {}


func _init(extract: OsmExtract, elevation: ElevationModel, bounds: Rect2) -> void:
	_extract = extract
	_elevation = elevation
	_bounds = bounds


func build() -> void:
	var ways: Array[OsmExtract.Way] = []
	for way: OsmExtract.Way in _extract.ways.values():
		if RoadAttributes.is_road(way):
			ways.append(way)
	ways = _open_underpasses(ways)
	_split_at_nodes(ways)
	_merge_pieces()
	for piece: Piece in _pieces:
		_sample_piece(piece)
	_solve_heights()
	_create_segments()


## Höhe der Straße an einem OSM-Knoten oder NAN.
func height_of_node(osm_node: int) -> float:
	return _heights[_node_samples[osm_node]] if _node_samples.has(osm_node) else NAN


## Kurze Unterführungen werden offen gebaut: Die obere Straße erhält eine Brücke.
func _open_underpasses(ways: Array[OsmExtract.Way]) -> Array[OsmExtract.Way]:
	var cuts: Dictionary[int, Array] = {}
	for lower: OsmExtract.Way in ways:
		if lower.tag("tunnel") in ["", "no"]:
			continue
		lower.tags.erase("tunnel")
		if lower.tag("layer").is_empty():
			lower.tags["layer"] = "-1"
		var line: PackedVector2Array = _extract.line_of(lower)
		var half: float = RoadAttributes.create_segment(lower).width * 0.5 + 3.0
		for upper: OsmExtract.Way in ways:
			if upper == lower or upper.tag("layer").to_int() < 0 or upper.tag("bridge") == "yes":
				continue
			# Die eigene Fortsetzung hinter der Unterführung ist keine Kreuzung.
			if lower.nodes[0] in upper.nodes or lower.nodes[-1] in upper.nodes:
				continue
			var at: float = _crossing_distance(_extract.line_of(upper), line)
			if at >= 0.0:
				var list: Array = cuts.get(upper.id, [])
				list.append(Vector2(at - half, at + half))
				cuts[upper.id] = list
	var result: Array[OsmExtract.Way] = []
	for way: OsmExtract.Way in ways:
		if cuts.has(way.id):
			result.append_array(_cut_bridges(way, cuts[way.id]))
		else:
			result.append(way)
	return result


## Strecke entlang [param line] bis zum Schnitt mit [param other], sonst -1.
static func _crossing_distance(line: PackedVector2Array, other: PackedVector2Array) -> float:
	var travelled: float = 0.0
	for i: int in range(1, line.size()):
		for j: int in range(1, other.size()):
			var hit: Variant = Geometry2D.segment_intersects_segment(
				line[i - 1], line[i], other[j - 1], other[j]
			)
			if hit != null:
				var point: Vector2 = hit
				return travelled + line[i - 1].distance_to(point)
		travelled += line[i - 1].distance_to(line[i])
	return -1.0


func _cut_bridges(way: OsmExtract.Way, spans: Array) -> Array[OsmExtract.Way]:
	spans.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var borders: PackedFloat32Array = []
	for span: Vector2 in spans:
		if borders.is_empty() or span.x > borders[-1] + 1.0:
			borders.append(span.x)
			borders.append(span.y)
		else:
			borders[-1] = maxf(borders[-1], span.y)
	var result: Array[OsmExtract.Way] = []
	var current: PackedInt64Array = [way.nodes[0]]
	var travelled: float = 0.0
	var next: int = 0
	var on_bridge: bool = false
	for index: int in range(1, way.nodes.size()):
		var from: Vector2 = _extract.positions[way.nodes[index - 1]]
		var to: Vector2 = _extract.positions[way.nodes[index]]
		var length: float = from.distance_to(to)
		while next < borders.size() and borders[next] < travelled + length:
			var node: int = _next_virtual_node
			_next_virtual_node -= 1
			var share: float = maxf(0.0, borders[next] - travelled) / maxf(length, 0.01)
			_extract.positions[node] = from.lerp(to, share)
			current.append(node)
			result.append(_copy_way(way, current, on_bridge))
			current = [node]
			on_bridge = not on_bridge
			next += 1
		travelled += length
		current.append(way.nodes[index])
	result.append(_copy_way(way, current, on_bridge))
	return result


static func _copy_way(
	way: OsmExtract.Way, nodes: PackedInt64Array, on_bridge: bool
) -> OsmExtract.Way:
	var copy: OsmExtract.Way = OsmExtract.Way.new()
	copy.id = way.id
	copy.nodes = nodes
	copy.tags = way.tags.duplicate()
	if on_bridge:
		copy.tags["bridge"] = "yes"
		copy.tags["layer"] = str(way.tag("layer").to_int() + 1)
	return copy


func _split_at_nodes(ways: Array[OsmExtract.Way]) -> void:
	# Fahrstraßen teilen sich nur an Fahrstraßen, Wege an allem.
	var road_uses: Dictionary[int, int] = {}
	var all_uses: Dictionary[int, int] = {}
	for way: OsmExtract.Way in ways:
		var drivable: bool = WorldTypes.is_drivable(RoadAttributes.create_segment(way).road_class)
		for index: int in way.nodes.size():
			var node: int = way.nodes[index]
			var ends: int = 1 if index == 0 or index == way.nodes.size() - 1 else 2
			all_uses[node] = all_uses.get(node, 0) + ends
			if drivable:
				road_uses[node] = road_uses.get(node, 0) + ends
	for way: OsmExtract.Way in ways:
		var segment: RoadSegment = RoadAttributes.create_segment(way)
		var uses: Dictionary[int, int] = road_uses if segment.is_drivable() else all_uses
		var current: PackedInt64Array = []
		for index: int in way.nodes.size():
			var node: int = way.nodes[index]
			if not _extract.positions.has(node) or not _bounds.has_point(_extract.positions[node]):
				_add_piece(way, current)
				current = []
				continue
			current.append(node)
			var is_corner: bool = (
				segment.is_drivable() and index > 0 and index < way.nodes.size() - 1
				and _is_corner(way.nodes[index - 1], node, way.nodes[index + 1])
			)
			if (uses[node] > 2 or is_corner) and current.size() > 1:
				_add_piece(way, current)
				current = [node]
		_add_piece(way, current)


## Ob eine Linie an [param node] so scharf abknickt, dass die Kreuzungen sie ausrunden müssen.
func _is_corner(before: int, node: int, after: int) -> bool:
	var places: Dictionary[int, Vector2] = _extract.positions
	if not (places.has(before) and places.has(node) and places.has(after)):
		return false
	return absf((places[node] - places[before]).angle_to(places[after] - places[node])) > _CORNER_ANGLE


func _add_piece(way: OsmExtract.Way, nodes: PackedInt64Array) -> void:
	if nodes.size() < 2:
		return
	var piece: Piece = Piece.new()
	piece.segment = RoadAttributes.create_segment(way)
	piece.segment.set_meta(&"sidewalk", _sidewalk_tag(way))
	piece.key = RoadAttributes.merge_key(way, piece.segment)
	piece.nodes = nodes
	piece.layer = way.tag("layer").to_int()
	if piece.layer == 0 and piece.segment.bridge:
		piece.layer = 1
	_pieces.append(piece)


static func _sidewalk_tag(way: OsmExtract.Way) -> String:
	if not way.tag("sidewalk").is_empty():
		return way.tag("sidewalk")
	if way.tag("sidewalk:both") == "yes":
		return "both"
	return "no" if way.tag("sidewalk:both") in ["no", "separate"] else ""


## Fasst Abschnitte gleicher Bauart zusammen, die sich ohne Abzweig fortsetzen.
func _merge_pieces() -> void:
	var at_node: Dictionary[int, Array] = {}
	for piece: Piece in _pieces:
		for node: int in [piece.nodes[0], piece.nodes[-1]] as Array[int]:
			var list: Array = at_node.get(node, [])
			list.append(piece)
			at_node[node] = list
	var removed: Dictionary[Piece, bool] = {}
	for node: int in at_node:
		var list: Array = at_node[node]
		if list.size() != 2 or list[0] == list[1]:
			continue
		var first: Piece = list[0]
		var second: Piece = list[1]
		if first.key != second.key:
			continue
		var before: int = first.nodes[-2] if first.nodes[-1] == node else first.nodes[1]
		var after: int = second.nodes[1] if second.nodes[0] == node else second.nodes[-2]
		if first.segment.is_drivable() and _is_corner(before, node, after):
			continue
		if first.nodes[-1] != node:
			if second.nodes[-1] == node:
				var swap: Piece = first
				first = second
				second = swap
			elif first.segment.oneway:
				continue
			else:
				first.nodes.reverse()
		if second.nodes[0] != node:
			if second.segment.oneway:
				continue
			second.nodes.reverse()
		first.nodes.append_array(second.nodes.slice(1))
		removed[second] = true
		var far: Array = at_node[second.nodes[-1]]
		far[far.find(second)] = first
	_pieces = _pieces.filter(func(piece: Piece) -> bool: return not removed.has(piece))


func _sample_piece(piece: Piece) -> void:
	var line: PackedVector2Array = []
	for node: int in piece.nodes:
		line.append(_extract.positions[node])
	var closed: bool = piece.nodes[0] == piece.nodes[-1]
	piece.samples.append(_node_sample(piece, 0))
	for index: int in range(1, line.size()):
		var a: Vector2 = line[index - 1]
		var b: Vector2 = line[index]
		var length: float = a.distance_to(b)
		var before: Vector2 = a * 2.0 - b
		var after: Vector2 = b * 2.0 - a
		if index > 1 or closed:
			before = _soft_neighbor(line[index - 2] if index > 1 else line[-2], a, b, before)
		if index < line.size() - 1 or closed:
			after = _soft_neighbor(line[index + 1] if index < line.size() - 1 else line[1], b, a, after)
		var straight: bool = (
			absf((a - before).angle_to(b - a)) < 0.02 and absf((b - a).angle_to(after - b)) < 0.02
		)
		var parts: int = ceili(length / (_STRAIGHT_SPACING if straight else _CURVE_SPACING))
		for part: int in range(1, parts):
			var point: Vector2 = _centripetal(before, a, b, after, part / float(parts))
			_connect(piece, _add_sample(piece, point))
		var next: int = _node_sample(piece, index)
		if next != piece.samples[-1]:
			_connect(piece, next)


## Nachbarpunkt für die Kurve; an echten Ecken geradeaus verlängert.
static func _soft_neighbor(
	neighbor: Vector2, corner: Vector2, other: Vector2, straight: Vector2
) -> Vector2:
	if neighbor.is_equal_approx(corner):
		return straight
	var bend: float = absf((corner - neighbor).angle_to(other - corner))
	return straight if bend > _CORNER_ANGLE else neighbor


## Zentripetale Catmull-Rom-Kurve zwischen [param b] und [param c].
static func _centripetal(a: Vector2, b: Vector2, c: Vector2, d: Vector2, share: float) -> Vector2:
	var t1: float = maxf(sqrt(a.distance_to(b)), 0.01)
	var t2: float = t1 + maxf(sqrt(b.distance_to(c)), 0.01)
	var t3: float = t2 + maxf(sqrt(c.distance_to(d)), 0.01)
	var t: float = lerpf(t1, t2, share)
	var a1: Vector2 = a.lerp(b, t / t1)
	var a2: Vector2 = b.lerp(c, (t - t1) / (t2 - t1))
	var a3: Vector2 = c.lerp(d, (t - t2) / (t3 - t2))
	var b1: Vector2 = a1.lerp(a2, t / t2)
	var b2: Vector2 = a2.lerp(a3, (t - t1) / (t3 - t1))
	return b1.lerp(b2, (t - t1) / (t2 - t1))


func _node_sample(piece: Piece, index: int) -> int:
	var node: int = piece.nodes[index]
	if not _node_samples.has(node):
		_node_samples[node] = _add_sample(piece, _extract.positions[node])
	return _node_samples[node]


func _add_sample(piece: Piece, position: Vector2) -> int:
	var height: float = _elevation.height_at(position)
	_positions.append(position)
	_heights.append(height)
	_targets.append(height)
	_pulls.append(0.0 if piece.segment.bridge else _pull_of(piece.segment.road_class))
	_neighbors.append(PackedInt32Array())
	return _positions.size() - 1


## Wie eng die Straße dem Gelände folgt. Autobahnen liegen auf Dämmen und in Einschnitten.
static func _pull_of(road_class: WorldTypes.RoadClass) -> float:
	match road_class:
		WorldTypes.RoadClass.MOTORWAY, WorldTypes.RoadClass.LINK:
			return 0.015
		WorldTypes.RoadClass.MAIN, WorldTypes.RoadClass.MINOR:
			return 0.03
		WorldTypes.RoadClass.TRACK, WorldTypes.RoadClass.PATH, WorldTypes.RoadClass.STEPS:
			return 0.15
	return 0.06


func _connect(piece: Piece, sample: int) -> void:
	var previous: int = piece.samples[-1]
	_neighbors[previous].append(sample)
	_neighbors[sample].append(previous)
	piece.samples.append(sample)


func _solve_heights() -> void:
	_span_bridges()
	_relax(_SMOOTHING_PASSES)
	_span_bridges()
	var crossings: Array[Crossing] = _find_crossings()
	var edges: Array[Vector2i] = []
	var limits: PackedFloat32Array = []
	_collect_gradient_limits(edges, limits)
	for round_index: int in _CROSSING_ROUNDS:
		for crossing: Crossing in crossings:
			var gap: float = _heights[crossing.upper[0]] - _heights[crossing.lower[0]]
			var missing: float = crossing.clearance - gap
			if missing > 0.0:
				_shift(crossing.upper, missing * 0.6)
				_shift(crossing.lower, -missing * 0.4)
		if round_index < _CROSSING_ROUNDS - 1:
			_relax(6)
		_limit_gradients(edges, limits)


## Brücken verlaufen gestreckt von Widerlager zu Widerlager. Die gewöhnliche
## Glättung käme auf langen Brücken nicht zum Ende und ließe sie durchhängen.
func _span_bridges() -> void:
	const PASSES: int = 500
	const OVERSHOOT: float = 1.9
	var free: PackedInt32Array = []
	for sample: int in _pulls.size():
		if _pulls[sample] == 0.0 and _neighbors[sample].size() > 1:
			free.append(sample)
	for _pass: int in PASSES:
		var largest: float = 0.0
		for sample: int in free:
			var total: float = 0.0
			var weight: float = 0.0
			for other: int in _neighbors[sample]:
				var share: float = 1.0 / maxf(_positions[sample].distance_to(_positions[other]), 0.5)
				total += _heights[other] * share
				weight += share
			var change: float = (total / weight - _heights[sample]) * OVERSHOOT
			_heights[sample] += change
			largest = maxf(largest, absf(change))
		if largest < 0.001:
			return


## Größte zulässige Höhendifferenz je Strecke, abhängig von der Straßenklasse.
func _collect_gradient_limits(edges: Array[Vector2i], limits: PackedFloat32Array) -> void:
	for piece: Piece in _pieces:
		if not _MAX_GRADIENTS.has(piece.segment.road_class):
			continue
		var gradient: float = _MAX_GRADIENTS[piece.segment.road_class]
		for index: int in range(1, piece.samples.size()):
			var edge: Vector2i = Vector2i(piece.samples[index - 1], piece.samples[index])
			edges.append(edge)
			limits.append(gradient * _positions[edge.x].distance_to(_positions[edge.y]))


func _limit_gradients(edges: Array[Vector2i], limits: PackedFloat32Array) -> void:
	for _pass: int in _GRADIENT_PASSES:
		var changed: bool = false
		for index: int in edges.size():
			var edge: Vector2i = edges[index]
			var rise: float = _heights[edge.y] - _heights[edge.x]
			var excess: float = absf(rise) - limits[index]
			if excess > 0.001:
				var shift: float = signf(rise) * excess * 0.5
				_heights[edge.x] += shift
				_heights[edge.y] -= shift
				changed = true
		if not changed:
			return


func _relax(passes: int) -> void:
	for _pass: int in passes:
		for sample: int in _heights.size():
			var linked: PackedInt32Array = _neighbors[sample]
			if linked.is_empty():
				continue
			var total: float = 0.0
			var weight: float = 0.0
			for other: int in linked:
				var share: float = 1.0 / maxf(_positions[sample].distance_to(_positions[other]), 0.5)
				total += _heights[other] * share
				weight += share
			_heights[sample] = lerpf(total / weight, _targets[sample], _pulls[sample])


func _find_crossings() -> Array[Crossing]:
	var index: EdgeIndex = EdgeIndex.new()
	var first_samples: PackedInt32Array = []
	var second_samples: PackedInt32Array = []
	for number: int in _pieces.size():
		var samples: PackedInt32Array = _pieces[number].samples
		for i: int in range(1, samples.size()):
			index.add(_positions[samples[i - 1]], _positions[samples[i]], number)
			first_samples.append(samples[i - 1])
			second_samples.append(samples[i])
	var crossings: Array[Crossing] = []
	for edge: int in index.starts.size():
		var piece: Piece = _pieces[index.owners[edge]]
		if piece.layer <= 0 and not piece.segment.bridge:
			continue
		var middle: Vector2 = (index.starts[edge] + index.ends[edge]) * 0.5
		for other: int in index.near(middle, 5.0):
			var lower: Piece = _pieces[index.owners[other]]
			if lower.layer >= piece.layer:
				continue
			# Die Anschlussstraße berührt die Brücke an deren Ende, kreuzt sie aber nicht.
			if (
				first_samples[other] in [first_samples[edge], second_samples[edge]]
				or second_samples[other] in [first_samples[edge], second_samples[edge]]
			):
				continue
			var hit: Variant = Geometry2D.segment_intersects_segment(
				index.starts[edge], index.ends[edge], index.starts[other], index.ends[other]
			)
			if hit == null:
				continue
			var crossing: Crossing = Crossing.new()
			crossing.upper = [first_samples[edge], second_samples[edge]]
			crossing.lower = [first_samples[other], second_samples[other]]
			crossing.clearance = (
				_ROAD_CLEARANCE if lower.segment.is_drivable() else _PATH_CLEARANCE
			)
			crossings.append(crossing)
	return crossings


## Hebt die Umgebung eines Punkts entlang der Straßen mit sanfter Rampe.
func _shift(origin: PackedInt32Array, amount: float) -> void:
	var radius: float = clampf(absf(amount) * _RAMP_PER_METER, 90.0, 250.0)
	var distances: Dictionary[int, float] = {}
	var open: Array[int] = []
	for sample: int in origin:
		distances[sample] = 0.0
		open.append(sample)
	while not open.is_empty():
		var current: int = open.pop_front()
		for next: int in _neighbors[current]:
			var distance: float = (
				distances[current] + _positions[current].distance_to(_positions[next])
			)
			if distance < radius and distance < distances.get(next, INF):
				distances[next] = distance
				open.append(next)
	for sample: int in distances:
		_heights[sample] += amount * (0.5 + 0.5 * cos(PI * distances[sample] / radius))


func _create_segments() -> void:
	var node_indices: Dictionary[int, int] = {}
	for piece: Piece in _pieces:
		var segment: RoadSegment = piece.segment
		for sample: int in piece.samples:
			var position: Vector2 = _positions[sample]
			segment.points.append(Vector3(position.x, _heights[sample], position.y))
		segment.start_node = _node_index(piece.nodes[0], node_indices)
		segment.end_node = _node_index(piece.nodes[-1], node_indices)
		segments.append(segment)


func _node_index(osm_node: int, indices: Dictionary[int, int]) -> int:
	if not indices.has(osm_node):
		indices[osm_node] = node_positions.size()
		var sample: int = _node_samples[osm_node]
		var position: Vector2 = _positions[sample]
		node_positions.append(Vector3(position.x, _heights[sample], position.y))
		node_osm_ids.append(osm_node)
	return indices[osm_node]
