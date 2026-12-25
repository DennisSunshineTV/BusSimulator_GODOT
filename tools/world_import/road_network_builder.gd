class_name RoadNetworkBuilder
extends RefCounted
## Baut aus OSM-Wegen ein Straßennetz: Abschnitte zwischen Knoten mit weichen Kurven aus
## [RoadCurve]. Die Höhen bestimmt [RoadProfile].


class Piece:
	extends RefCounted
	var segment: RoadSegment
	var key: String
	var nodes: PackedInt64Array
	var layer: int
	var samples: PackedInt32Array


## Merkmal der Abschnitte: 1, wo der Anfang, und 2, wo das Ende zur durchgehenden Straße gehört.
const THROUGH: StringName = &"through"
## Durchfahrtshöhe plus Überbau der Brücke.
const _ROAD_CLEARANCE: float = 5.7
const _PATH_CLEARANCE: float = 4.0

var segments: Array[RoadSegment] = []
## Lage je Netzknoten; die Knotennummern der Abschnitte verweisen hierauf.
var node_positions: PackedVector3Array = []
var node_osm_ids: PackedInt64Array = []

var _extract: OsmExtract
var _areas: Array[OsmExtract.Area]
var _elevation: ElevationModel
var _bounds: Rect2
var _pieces: Array[Piece] = []
var _profile: RoadProfile = RoadProfile.new()
var _node_samples: Dictionary[int, int] = {}


func _init(
	extract: OsmExtract, areas: Array[OsmExtract.Area], elevation: ElevationModel, bounds: Rect2
) -> void:
	_extract = extract
	_areas = areas
	_elevation = elevation
	_bounds = bounds


func build() -> void:
	_mark_bus_lines()
	var ways: Array[OsmExtract.Way] = []
	for way: OsmExtract.Way in _extract.ways.values():
		if RoadAttributes.is_road(way):
			ways.append(way)
	ways = ShoreTrimmer.new(_extract, _areas).trim(ways)
	ways = UnderpassOpener.new(_extract).open(ways)
	_split_at_nodes(ways)
	_merge_pieces()
	for piece: Piece in _pieces:
		_sample_piece(piece)
	_mark_seams()
	_profile.solve(_find_crossings())
	_create_segments()


## Kennzeichnet alle Wege, über die eine Buslinie führt.
func _mark_bus_lines() -> void:
	for relation: OsmExtract.Relation in _extract.relations.values():
		if relation.tag("route") != "bus":
			continue
		for member: Array in relation.members:
			var way: OsmExtract.Way = _extract.ways.get(member[1]) if member[0] == "way" else null
			if way != null and way.tag("highway") not in ["", "platform"]:
				way.tags[RoadAttributes.BUS_TAG] = "yes"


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
			if not _extract.positions.has(node):
				_add_piece(way, current)
				current = []
				continue
			if not _bounds.has_point(_extract.positions[node]):
				if not current.is_empty():
					current.append(_add_edge_node(way.nodes[index - 1], node))
				_add_piece(way, current)
				current = []
				continue
			if current.is_empty() and index > 0 and _extract.positions.has(way.nodes[index - 1]):
				current.append(_add_edge_node(node, way.nodes[index - 1]))
			current.append(node)
			var is_corner: bool = (
				segment.is_drivable() and index > 0 and index < way.nodes.size() - 1
				and _is_corner(way.nodes[index - 1], node, way.nodes[index + 1])
			)
			if (uses[node] > 2 or is_corner) and current.size() > 1:
				_add_piece(way, current)
				current = [node]
		_add_piece(way, current)


## Straßen enden kurz hinter dem Rand der Welt, damit auch das Gelände dort an sie angepasst ist.
func _add_edge_node(inside: int, outside: int) -> int:
	const BEYOND: float = 6.0
	var from: Vector2 = _extract.positions[inside]
	var step: Vector2 = _extract.positions[outside] - from
	var share: float = 1.0
	for axis: int in 2:
		if step[axis] != 0.0:
			var edge: float = _bounds.end[axis] if step[axis] > 0.0 else _bounds.position[axis]
			share = minf(share, (edge - from[axis]) / step[axis])
	var beyond: Vector2 = (step.normalized() * BEYOND).limit_length((1.0 - share) * step.length())
	return _extract.add_node(from + step * share + beyond)


## Ob eine Linie an [param node] so scharf abknickt, dass die Kreuzungen sie ausrunden müssen.
func _is_corner(before: int, node: int, after: int) -> bool:
	var places: Dictionary[int, Vector2] = _extract.positions
	if not (places.has(before) and places.has(node) and places.has(after)):
		return false
	return RoadCurve.is_corner(places[before], places[node], places[after])


func _add_piece(way: OsmExtract.Way, nodes: PackedInt64Array) -> void:
	if nodes.size() < 2:
		return
	var piece: Piece = Piece.new()
	piece.segment = RoadAttributes.create_segment(way)
	piece.segment.set_meta(&"sidewalk", _sidewalk_tag(way))
	if way.tags.has(RoadAttributes.BUS_TAG):
		piece.segment.set_meta(&"bus", true)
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
		var is_facing: bool = (first.nodes[-1] == node) == (second.nodes[-1] == node)
		if is_facing and RoadAttributes.is_lopsided(first.segment):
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
	piece.samples.append(_node_sample(piece, 0))
	for index: int in range(1, line.size()):
		for point: Vector2 in RoadCurve.between(line, index, piece.nodes[0] == piece.nodes[-1]):
			_connect(piece, _add_sample(piece, point))
		var next: int = _node_sample(piece, index)
		if next != piece.samples[-1]:
			_connect(piece, next)


func _mark_seams() -> void:
	var ends: Dictionary[int, int] = {}
	for piece: Piece in _pieces:
		for sample: int in [piece.samples[0], piece.samples[-1]] as Array[int]:
			ends[sample] = ends.get(sample, 0) + 1
	for sample: int in ends:
		if ends[sample] == 2 and _profile.links_at(sample).size() == 2:
			_profile.seams.append(sample)


func _node_sample(piece: Piece, index: int) -> int:
	var node: int = piece.nodes[index]
	if not _node_samples.has(node):
		_node_samples[node] = _add_sample(piece, _extract.positions[node])
	return _node_samples[node]


func _add_sample(piece: Piece, position: Vector2) -> int:
	return _profile.add_sample(position, _elevation.height_at(position), piece.segment)


func _connect(piece: Piece, sample: int) -> void:
	_profile.connect_samples(piece.samples[-1], sample, piece.segment)
	piece.samples.append(sample)


func _find_crossings() -> Array[RoadProfile.Crossing]:
	var positions: PackedVector2Array = _profile.positions
	var index: EdgeIndex = EdgeIndex.new()
	var first_samples: PackedInt32Array = []
	var second_samples: PackedInt32Array = []
	for number: int in _pieces.size():
		var samples: PackedInt32Array = _pieces[number].samples
		for i: int in range(1, samples.size()):
			index.add(positions[samples[i - 1]], positions[samples[i]], number)
			first_samples.append(samples[i - 1])
			second_samples.append(samples[i])
	var crossings: Array[RoadProfile.Crossing] = []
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
			var crossing: RoadProfile.Crossing = RoadProfile.Crossing.new(
				[first_samples[edge], second_samples[edge]], [first_samples[other], second_samples[other]],
				_ROAD_CLEARANCE if lower.segment.is_drivable() else _PATH_CLEARANCE
			)
			crossing.share_by_rank(piece.segment.rank(), lower.segment.rank())
			crossings.append(crossing)
	return crossings


func _create_segments() -> void:
	var node_indices: Dictionary[int, int] = {}
	for piece: Piece in _pieces:
		var segment: RoadSegment = piece.segment
		for sample: int in piece.samples:
			var position: Vector2 = _profile.positions[sample]
			segment.points.append(Vector3(position.x, _profile.heights[sample], position.y))
		segment.start_node = _node_index(piece.nodes[0], node_indices)
		segment.end_node = _node_index(piece.nodes[-1], node_indices)
		segment.set_meta(THROUGH, (
			(1 if _profile.runs_through(piece.samples[0], piece.samples[1]) else 0)
			+ (2 if _profile.runs_through(piece.samples[-1], piece.samples[-2]) else 0)
		))
		segments.append(segment)


func _node_index(osm_node: int, indices: Dictionary[int, int]) -> int:
	if not indices.has(osm_node):
		indices[osm_node] = node_positions.size()
		var sample: int = _node_samples[osm_node]
		var position: Vector2 = _profile.positions[sample]
		node_positions.append(Vector3(position.x, _profile.heights[sample], position.y))
		node_osm_ids.append(osm_node)
	return indices[osm_node]
