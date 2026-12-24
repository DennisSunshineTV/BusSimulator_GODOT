class_name PavementIndex
extends RefCounted
## Höhe von Fahrbahnen, Kreuzungen und Gehwegen samt ihren Ecken an beliebigen Stellen.


## Gehweg entlang einer Bordsteinkurve.
class CornerWalk:
	extends RefCounted
	var line: PackedVector3Array
	var outward: PackedVector3Array
	var widths: PackedFloat32Array


## Lage einer Strecke in ihrer Straße.
const _FIRST: int = 1
const _LAST: int = 2
## Größerer Höhenunterschied bedeutet: Die Straße liegt darüber oder darunter.
const _SAME_LEVEL: float = 2.0
const _CELL: float = 64.0
const _REACH: float = 9.0

var _segments: Array[RoadSegment]
var _junctions: Array[RoadJunction]
var _roads: EdgeIndex = EdgeIndex.new()
## Höhen und halbe Breiten an beiden Enden jeder Strecke.
var _road_heights: PackedVector2Array = []
var _road_halves: PackedVector2Array = []
var _road_places: PackedByteArray = []
var _outlines: Array[PackedVector2Array] = []
var _corners: Array[Array] = []
var _junctions_at: Dictionary[Vector2i, PackedInt32Array] = {}


func _init(segments: Array[RoadSegment], junctions: Array[RoadJunction]) -> void:
	_segments = segments
	_junctions = junctions
	for number: int in segments.size():
		var segment: RoadSegment = segments[number]
		if not segment.is_drivable():
			continue
		# Den Rest bis zur Mitte bildet die Kreuzung.
		var geometry: RoadGeometry = RoadGeometry.create(segment)
		var line: PackedVector3Array = geometry.points
		for index: int in range(1, line.size()):
			_roads.add(_flat(line[index - 1]), _flat(line[index]), number)
			_road_heights.append(Vector2(line[index - 1].y, line[index].y))
			_road_halves.append(Vector2(geometry.halves[index - 1], geometry.halves[index]))
			_road_places.append(
				(_FIRST if index == 1 else 0) + (_LAST if index == line.size() - 1 else 0)
			)
	for number: int in junctions.size():
		var outline: PackedVector2Array = []
		for point: Vector3 in junctions[number].outline:
			outline.append(_flat(point))
		_outlines.append(outline)
		_corners.append(_corners_of(junctions[number]))
		var cell: Vector2i = _cell_of(junctions[number].center)
		var list: PackedInt32Array = _junctions_at.get(cell, PackedInt32Array())
		list.append(number)
		_junctions_at[cell] = list


## Höhe der befestigten Fläche an einer Stelle, sonst NAN.
func height_at(place: Vector3) -> float:
	var height: float = _road_height_at(place)
	if not is_nan(height):
		return height
	var flat: Vector2 = _flat(place)
	var home: Vector2i = _cell_of(place)
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			var near: PackedInt32Array = _junctions_at.get(home + Vector2i(x, y), PackedInt32Array())
			for number: int in near:
				var junction: RoadJunction = _junctions[number]
				if absf(junction.center.y - place.y) > _SAME_LEVEL:
					continue
				if Geometry2D.is_point_in_polygon(flat, _outlines[number]):
					return junction.height_at(flat, junction.center.y)
				for corner: CornerWalk in _corners[number]:
					height = _corner_height_at(corner, flat)
					if not is_nan(height):
						return height
	return NAN


func _road_height_at(place: Vector3) -> float:
	var flat: Vector2 = _flat(place)
	var nearest: float = INF
	var result: float = NAN
	for edge: int in _roads.near(flat, _REACH):
		var a: Vector2 = _roads.starts[edge]
		var b: Vector2 = _roads.ends[edge]
		var along: float = (flat - a).dot(b - a) / maxf(a.distance_squared_to(b), 0.000001)
		if along < -0.001 and _road_places[edge] & _FIRST != 0:
			continue
		if along > 1.001 and _road_places[edge] & _LAST != 0:
			continue
		along = clampf(along, 0.0, 1.0)
		var closest: Vector2 = a.lerp(b, along)
		if closest.distance_to(flat) >= nearest:
			continue
		var road: RoadSegment = _segments[_roads.owners[edge]]
		var is_right: bool = (b - a).cross(flat - a) > 0.0
		var walk: float = road.sidewalk_right if is_right else road.sidewalk_left
		var beyond: float = closest.distance_to(flat) - lerpf(
			_road_halves[edge].x, _road_halves[edge].y, along
		)
		if beyond > walk:
			continue
		var height: float = lerpf(_road_heights[edge].x, _road_heights[edge].y, along)
		if absf(height - place.y) < _SAME_LEVEL:
			nearest = closest.distance_to(flat)
			result = height + (RoadsideMesher.walk_height(walk, 1.0, beyond) if beyond > 0.0 else 0.0)
	return result


static func _corners_of(junction: RoadJunction) -> Array[CornerWalk]:
	var result: Array[CornerWalk] = []
	for index: int in junction.corners.size():
		if junction.corners[index].size() < 2 or junction.corner_sidewalks[index].is_zero_approx():
			continue
		var corner: CornerWalk = CornerWalk.new()
		corner.line = junction.corners[index]
		corner.outward = RoadEdge.corner_directions(corner.line)
		corner.widths = RoadEdge.corner_widths(corner.line, junction.corner_sidewalks[index])
		result.append(corner)
	return result


static func _corner_height_at(corner: CornerWalk, flat: Vector2) -> float:
	for index: int in range(1, corner.line.size()):
		var a: Vector2 = _flat(corner.line[index - 1])
		var b: Vector2 = _flat(corner.line[index])
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(flat, a, b)
		var share: float = a.distance_to(closest) / maxf(a.distance_to(b), 0.001)
		var walk: float = lerpf(corner.widths[index - 1], corner.widths[index], share)
		var beyond: float = closest.distance_to(flat)
		if beyond <= walk and (flat - closest).dot(_flat(corner.outward[index])) >= 0.0:
			return (
				lerpf(corner.line[index - 1].y, corner.line[index].y, share)
				+ RoadsideMesher.walk_height(walk, 1.0, beyond)
			)
	return NAN


static func _flat(place: Vector3) -> Vector2:
	return Vector2(place.x, place.z)


static func _cell_of(place: Vector3) -> Vector2i:
	return Vector2i(floori(place.x / _CELL), floori(place.z / _CELL))
