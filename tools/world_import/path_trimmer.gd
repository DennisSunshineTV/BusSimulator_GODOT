class_name PathTrimmer
extends RefCounted
## Lässt Wege am Straßenrand enden statt auf der Fahrbahnmitte.
##
## In OpenStreetMap reichen Wege bis zur Mittellinie der Straße. Mit eigener
## Steigung und eigenen Banketten lägen sie sonst auf der Fahrbahn.

const _STEP: float = 0.25
const _LONGEST_TRIM: float = 80.0
## Strecke, auf der sich der Weg der Straßenhöhe angleicht.
const _BLEND: float = 10.0
## Größerer Höhenunterschied bedeutet: Der Weg führt über oder unter der Straße.
const _SAME_LEVEL: float = 2.0
const _CELL: float = 64.0

var _segments: Array[RoadSegment]
var _junctions: Array[RoadJunction]
var _roads: EdgeIndex = EdgeIndex.new()
var _road_heights: PackedVector2Array = []
var _outlines: Array[PackedVector2Array] = []
var _junctions_at: Dictionary[Vector2i, PackedInt32Array] = {}


func _init(segments: Array[RoadSegment], junctions: Array[RoadJunction]) -> void:
	_segments = segments
	_junctions = junctions
	for number: int in segments.size():
		var segment: RoadSegment = segments[number]
		if not segment.is_drivable():
			continue
		for index: int in range(1, segment.points.size()):
			var a: Vector3 = segment.points[index - 1]
			var b: Vector3 = segment.points[index]
			_roads.add(Vector2(a.x, a.z), Vector2(b.x, b.z), number)
			_road_heights.append(Vector2(a.y, b.y))
	for number: int in junctions.size():
		var flat: PackedVector2Array = []
		for point: Vector3 in junctions[number].outline:
			flat.append(Vector2(point.x, point.z))
		_outlines.append(flat)
		var cell: Vector2i = _cell_of(junctions[number].center)
		var list: PackedInt32Array = _junctions_at.get(cell, PackedInt32Array())
		list.append(number)
		_junctions_at[cell] = list


## Kürzt alle Wege und liefert die verbleibenden Abschnitte.
func trim() -> Array[RoadSegment]:
	var result: Array[RoadSegment] = []
	for segment: RoadSegment in _segments:
		if segment.is_drivable():
			result.append(segment)
			continue
		var total: float = segment.length()
		segment.start_trim = _trim_end(segment, false)
		segment.end_trim = _trim_end(segment, true)
		if segment.start_trim + segment.end_trim < total - 0.5:
			result.append(segment)
	return result


func _trim_end(segment: RoadSegment, from_end: bool) -> float:
	var line: PackedVector3Array = segment.points.duplicate()
	if from_end:
		line.reverse()
	var limit: float = minf(segment.length(), _LONGEST_TRIM)
	var walked: float = 0.0
	var surface: float = NAN
	while walked < limit:
		var place: Vector3 = _along(line, walked)
		var height: float = _surface_at(place)
		if is_nan(height):
			break
		surface = height
		walked += _STEP
	if is_nan(surface):
		return 0.0
	var shift: float = surface - _along(line, walked).y
	var travelled: float = 0.0
	for index: int in line.size():
		if index > 0:
			travelled += line[index - 1].distance_to(line[index])
		var share: float = 1.0 - smoothstep(walked, walked + _BLEND, travelled)
		var target: int = line.size() - 1 - index if from_end else index
		var point: Vector3 = segment.points[target]
		# Innerhalb der Straße liegt der Weg flach auf deren Höhe.
		point.y = surface if travelled <= walked else point.y + shift * share
		segment.points[target] = point
	return walked


static func _along(line: PackedVector3Array, distance: float) -> Vector3:
	var travelled: float = 0.0
	for index: int in range(1, line.size()):
		var part: float = line[index - 1].distance_to(line[index])
		if travelled + part >= distance and part > 0.001:
			return line[index - 1].lerp(line[index], (distance - travelled) / part)
		travelled += part
	return line[-1]


## Straßenhöhe, wenn [param place] auf Fahrbahn, Gehweg oder Kreuzung liegt, sonst NAN.
func _surface_at(place: Vector3) -> float:
	var flat: Vector2 = Vector2(place.x, place.z)
	for edge: int in _roads.near(flat, 9.0):
		var a: Vector2 = _roads.starts[edge]
		var b: Vector2 = _roads.ends[edge]
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(flat, a, b)
		var road: RoadSegment = _segments[_roads.owners[edge]]
		var is_right: bool = (b - a).cross(flat - a) > 0.0
		var walk: float = road.sidewalk_right if is_right else road.sidewalk_left
		if closest.distance_to(flat) > road.width * 0.5 + walk:
			continue
		var share: float = a.distance_to(closest) / maxf(a.distance_to(b), 0.001)
		var height: float = lerpf(_road_heights[edge].x, _road_heights[edge].y, share)
		if absf(height - place.y) < _SAME_LEVEL:
			return height
	var home: Vector2i = _cell_of(place)
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			var near: PackedInt32Array = _junctions_at.get(home + Vector2i(x, y), PackedInt32Array())
			for number: int in near:
				if (
					absf(_junctions[number].center.y - place.y) < _SAME_LEVEL
					and Geometry2D.is_point_in_polygon(flat, _outlines[number])
				):
					return _junctions[number].center.y
	return NAN


static func _cell_of(place: Vector3) -> Vector2i:
	return Vector2i(floori(place.x / _CELL), floori(place.z / _CELL))
