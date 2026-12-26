class_name SurroundingsRoadMesher
extends RefCounted
## Fahrbahnbänder der Straßen aus [SurroundingsRoads] und die Laternen in den Orten.

## Über dem Gelände, damit dessen Dreiecke die Fahrbahn nirgends durchstoßen.
const _LIFT: float = 0.3
const _LAMP_SPACING: float = 38.0
const _LAMP_HEIGHT: float = 7.5

## Köpfe der Straßenlaternen.
var lamps: PackedVector3Array = []

var _relief: SurroundingsRelief
var _ground: GroundBuilder
var _parts: Dictionary[Vector2i, SurfaceBuilder] = {}


func _init(relief: SurroundingsRelief, ground: GroundBuilder) -> void:
	_relief = relief
	_ground = ground


func create_meshes(courses: Array[SurroundingsRoads.Course]) -> Array[ArrayMesh]:
	for course: SurroundingsRoads.Course in courses:
		_build(course)
	var result: Array[ArrayMesh] = []
	for builder: SurfaceBuilder in _parts.values():
		var mesh: ArrayMesh = ArrayMesh.new()
		builder.append_to(mesh, null)
		result.append(mesh)
	return result


func _build(course: SurroundingsRoads.Course) -> void:
	var places: PackedVector2Array = course.points
	var flags: PackedByteArray = course.bridges
	var heights: PackedFloat32Array = _profile(places, flags)
	var half: float = course.segment.width * 0.5
	var along: float = 0.0
	var before: PackedVector3Array = []
	var seed_value: float = absf(hash(course.points[0])) / float(1 << 32)
	for index: int in places.size():
		var forward: Vector2 = places[mini(index + 1, places.size() - 1)] - places[maxi(index - 1, 0)]
		var side: Vector2 = Vector2(-forward.y, forward.x).normalized() * half
		if index > 0:
			along += places[index].distance_to(places[index - 1])
		var row: PackedVector3Array = []
		for sign_value: float in [-1.0, 1.0] as Array[float]:
			var flat: Vector2 = places[index] + side * sign_value
			var height: float = heights[index]
			if flags[index] == 0 and (index == 0 or flags[index - 1] == 0):
				height = maxf(height, _relief.height_at(flat) + _LIFT)
			if course.start != null and index == 0:
				height = course.start.place.y
			elif course.end != null and index == places.size() - 1:
				height = course.end.place.y
			row.append(Vector3(flat.x, height, flat.y))
		if index > 0:
			var middle: Vector2 = (places[index] + places[index - 1]) * 0.5
			var is_town: bool = _ground.is_built_up(middle)
			var length: float = places[index].distance_to(places[index - 1])
			_add_piece(
				_part_at(middle), before, row, along - length, along, course.segment, is_town, seed_value
			)
			if is_town:
				_add_lamp(before[0].lerp(before[1], 0.5), row, along, length)
		before = row


## Höhe der Fahrbahn: auf dem Gelände, auf Brücken gerade zwischen ihren Enden.
func _profile(places: PackedVector2Array, flags: PackedByteArray) -> PackedFloat32Array:
	var result: PackedFloat32Array = []
	for place: Vector2 in places:
		result.append(_relief.height_at(place) + _LIFT)
	var index: int = 0
	while index < places.size():
		if flags[index] == 0:
			index += 1
			continue
		var last: int = index
		while flags[last] == 1:
			last += 1
		for between: int in range(index + 1, last):
			result[between] = lerpf(result[index], result[last], (between - index) / float(last - index))
		index = last
	return result


func _part_at(place: Vector2) -> SurfaceBuilder:
	var key: Vector2i = Vector2i((place / SurroundingsForests.PIECE).floor())
	if not _parts.has(key):
		_parts[key] = SurfaceBuilder.new()
	return _parts[key]


## Ein Stück Fahrbahn mit den Angaben, die road.gdshader erwartet.
static func _add_piece(
	builder: SurfaceBuilder, near: PackedVector3Array, far: PackedVector3Array, from: float, to: float,
	segment: RoadSegment, is_town: bool, seed_value: float
) -> void:
	const NO_YIELD: float = 1000.0
	var style: RoadMarkings.Style = RoadMarkings.Style.NONE
	if segment.road_class == WorldTypes.RoadClass.MOTORWAY:
		style = RoadMarkings.style_of(segment)
	elif RoadLanes.has_centre_line(segment):
		style = RoadMarkings.Style.TOWN if is_town else RoadMarkings.Style.RURAL
	elif segment.oneway and not is_town:
		style = RoadMarkings.Style.RAMP
	var half: float = segment.width * 0.5
	var inner: Vector2 = RoadLanes.inner_lines(segment, half)
	var normal: Vector3 = (far[1] - near[0]).cross(far[0] - near[1])
	normal = (normal if normal.y > 0.0 else -normal).normalized()
	var first: int = builder.vertices.size()
	for corner: int in 4:
		var row: PackedVector3Array = near if corner < 2 else far
		var side: float = -half if corner % 2 == 0 else half
		builder.add_vertex(
			row[corner % 2], normal, Vector2(side, from if corner < 2 else to), Color(1.0, 1.0, 0.5, seed_value)
		)
		builder.add_custom(Vector4(half, RoadMarkings.code(style, RoadLanes.middle_of(segment)), NO_YIELD, NO_YIELD))
		builder.add_second_uv(inner)
	builder.add_triangle(first, first + 2, first + 3)
	builder.add_triangle(first, first + 3, first + 1)


func _add_lamp(near: Vector3, row: PackedVector3Array, along: float, length: float) -> void:
	var number: int = floori(along / _LAMP_SPACING)
	if number > floori((along - length) / _LAMP_SPACING):
		var side: Vector3 = row[number % 2]
		lamps.append(side.lerp(near, 0.1) + Vector3.UP * _LAMP_HEIGHT)
