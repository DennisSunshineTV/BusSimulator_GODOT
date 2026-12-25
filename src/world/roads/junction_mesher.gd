class_name JunctionMesher
extends RefCounted
## Baut Kreuzungsflächen und ihre Bordsteinkurven.

var _index: WorldIndex
var _target: RoadSurfaces
var _roadside: RoadsideMesher


func _init(index: WorldIndex, target: RoadSurfaces, roadside: RoadsideMesher) -> void:
	_index = index
	_target = target
	_roadside = roadside


func add(junction: RoadJunction) -> void:
	var target: SurfaceBuilder = _target.road(junction.surface)
	var character: StreetCharacter = _index.character_of(junction)
	var look: Color = Color(1.0, 1.0, character.age, character.variation)
	var arms: JunctionArms = _index.arms_of(junction)
	var style: RoadMarkings.Style = (
		RoadMarkings.Style.RAMP if arms.is_on_motorway() else RoadMarkings.Style.NONE
	)
	var count: int = junction.outline.size()
	var center: int = _add_plain_point(target, junction.center - _target.origin, look, style)
	var flat: PackedVector2Array = []
	for point: Vector3 in junction.outline:
		flat.append(Vector2(point.x, point.z))
		_add_plain_point(target, point - _target.origin, look, style)
	# Umriss läuft gegen den Uhrzeigersinn, Vorderseiten im Uhrzeigersinn.
	if not junction.triangles.is_empty():
		var first: int = center + 1
		for point: Vector3 in junction.inner:
			_add_plain_point(target, point - _target.origin, look, style)
		for at: int in range(0, junction.triangles.size(), 3):
			target.add_triangle(
				first + junction.triangles[at], first + junction.triangles[at + 1],
				first + junction.triangles[at + 2]
			)
	elif _is_visible_from(flat, Vector2(junction.center.x, junction.center.z)):
		for index: int in count:
			target.add_triangle(center, center + 1 + (index + 1) % count, center + 1 + index)
	else:
		_triangulate(target, flat, center + 1)
	_add_junction_skirt(target, junction, flat, center + 1, look)
	ThroughMesher.add(_target.through_road(junction.surface), _target.origin, junction, arms)
	for index: int in junction.corners.size():
		_add_corner(junction, index, character)


## Punkt ohne Bezug zu einer Fahrspur; die Richtung in UV dreht das Muster der Ausbesserungen,
## von denen der Shader Autobahnen und Rampen freihält.
static func _add_plain_point(
	target: SurfaceBuilder, place: Vector3, look: Color, style: RoadMarkings.Style
) -> int:
	target.add_custom(Vector4(0.0, style, RoadMesher.NO_YIELD, RoadMesher.NO_YIELD))
	return target.add_vertex(place, Vector3.UP, Vector2.RIGHT, look)


## Ob ein Dreiecksfächer um [param center] den ganzen Umriss überdeckungsfrei füllt.
static func _is_visible_from(outline: PackedVector2Array, center: Vector2) -> bool:
	for index: int in outline.size():
		if (outline[index - 1] - center).cross(outline[index] - center) > 0.0001:
			return false
	return true


static func _triangulate(target: SurfaceBuilder, flat: PackedVector2Array, first: int) -> void:
	var triangles: PackedInt32Array = Polygons.triangulate(flat)
	for index: int in range(0, triangles.size(), 3):
		var a: int = triangles[index]
		var b: int = triangles[index + 1]
		var c: int = triangles[index + 2]
		if (flat[b] - flat[a]).cross(flat[c] - flat[a]) < 0.0:
			target.add_triangle(first + a, first + c, first + b)
		else:
			target.add_triangle(first + a, first + b, first + c)


## Schmaler, abfallender Saum unter den Anschlüssen; schließt Haarfugen zu den
## Straßen, deren Querschnitt eigene Eckpunkte hat.
func _add_junction_skirt(
	target: SurfaceBuilder, junction: RoadJunction, flat: PackedVector2Array, first: int, look: Color
) -> void:
	var count: int = flat.size()
	var origin: Vector3 = target.vertices[first] - junction.outline[0]
	var skirt: int = target.vertices.size()
	for index: int in count:
		var along: Vector2 = (flat[(index + 1) % count] - flat[index - 1]).normalized()
		var outward: Vector2 = Vector2(-along.y, along.x)
		_add_plain_point(
			target, junction.outline[index] + origin + Vector3(outward.x, -0.16, outward.y) * 0.3, look,
			RoadMarkings.Style.NONE
		)
	for index: int in count:
		var next: int = (index + 1) % count
		target.add_triangle(first + index, first + next, skirt + next)
		target.add_triangle(first + index, skirt + next, skirt + index)


## Bordsteinkurve; in der Mitte abgesenkt, damit man die Seitenstraße queren kann.
func _add_corner(junction: RoadJunction, number: int, character: StreetCharacter) -> void:
	const LEAST_LENGTH: float = 3.0
	const LEAST_TURN: float = deg_to_rad(20.0)
	# So weit wölbt sich die Fläche zwischen zwei Stützpunkten.
	const SURFACE_BULGE: float = 0.006
	var corner: PackedVector3Array = junction.corners[number]
	if corner.size() < 2:
		return
	var edge: RoadEdge = RoadEdge.new()
	edge.character = character
	edge.line = corner
	edge.outward = RoadEdge.corner_directions(corner)
	edge.along = RoadEdge.distances_along(corner)
	edge.sidewalks = RoadEdge.corner_widths(corner, junction.corner_sidewalks[number])
	var arms: JunctionArms = _index.arms_of(junction)
	edge.outward[0] = arms.across_at(corner[0], edge.outward[0])
	edge.outward[-1] = arms.across_at(corner[-1], edge.outward[-1])
	if arms.is_on_motorway():
		ThroughMesher.add_ramp_edge(
			_target.through_road(junction.surface), _target.origin, junction, edge
		)
	for index: int in corner.size():
		# Die Kreuzungsfläche steigt zur Mitte hin an und läge sonst stellenweise über der Rinne.
		var inner: Vector3 = edge.at(index, -RoadsideMesher.GUTTER_WIDTH, 0.0)
		var surface: float = junction.height_at(Vector2(inner.x, inner.z), inner.y)
		edge.gutter_rises.append(surface - inner.y + SURFACE_BULGE)
	edge.untangle()
	var length: float = edge.along[-1]
	# Gegenüber einer Einmündung läuft der Bord gerade durch.
	var is_turning: bool = edge.outward[0].angle_to(edge.outward[-1]) > LEAST_TURN
	for index: int in corner.size():
		var from_end: float = minf(edge.along[index], length - edge.along[index])
		var lowered: float = 0.0
		if is_turning and length > LEAST_LENGTH:
			lowered = smoothstep(0.12, 0.3, from_end / length)
		edge.kerbs.append(lerpf(1.0, KerbPlan.LOWERED, lowered))
		edge.joined.append(int(
			_is_at_yard(corner[index] + edge.outward[index] * (edge.sidewalks[index] + RoadMesher.YARD_PROBE))
		))
	_roadside.add(edge)


func _is_at_yard(place: Vector3) -> bool:
	return _index.yard_at(Vector2(place.x, place.z)) != null
