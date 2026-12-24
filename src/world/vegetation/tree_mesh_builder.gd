class_name TreeMeshBuilder
extends RefCounted
## Erzeugt aus einer [TreeSpecies] die Meshes ihrer Detailstufen.
##
## Vertexfarben: r = Blattflattern, g = Schwingung, b = Kronenlicht, a = Laub (1) / Holz (0).

enum Detail { FULL, REDUCED, FAR }

const _GOLDEN_ANGLE: float = 2.39996

var wood: SurfaceBuilder = SurfaceBuilder.new()
var leaves: SurfaceBuilder = SurfaceBuilder.new()

var _species: TreeSpecies
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _crown_center: Vector3
var _crown_size: Vector3


static func create(species: TreeSpecies, detail: Detail) -> TreeMeshBuilder:
	var builder: TreeMeshBuilder = TreeMeshBuilder.new()
	builder._species = species
	builder._random.seed = 4100 + species.id
	var low: float = species.height * species.crown_start
	builder._crown_center = Vector3(0.0, (low + species.height) * 0.5, 0.0)
	builder._crown_size = Vector3(
		species.crown_radius, (species.height - low) * 0.5, species.crown_radius
	)
	if detail == Detail.FAR:
		builder._build_far()
	elif species.leaf == TreeSpecies.Leaf.NEEDLE:
		builder._build_conifer(detail)
	else:
		builder._build_broadleaf(detail)
	return builder


func _shade(point: Vector3) -> float:
	var offset: Vector3 = (point - _crown_center) / _crown_size
	return clampf(offset.length() * 0.85 + offset.y * 0.2, 0.0, 1.0)


func _build_broadleaf(detail: Detail) -> void:
	var is_full: bool = detail == Detail.FULL
	var top: float = _species.height * 0.86
	var trunk: PackedVector3Array = [Vector3.ZERO]
	for step: int in range(1, 7):
		var wander: float = _species.crown_radius * 0.035 * step
		trunk.append(Vector3(
			_random.randf_range(-wander, wander), top * step / 6.0,
			_random.randf_range(-wander, wander)
		))
	_add_tube(trunk, _species.trunk_radius, _species.trunk_radius * 0.18, 8 if is_full else 5)
	var tips: PackedVector3Array = []
	for number: int in _species.branches:
		var share: float = (number + 0.5) / _species.branches
		var start_height: float = lerpf(_species.crown_start * 0.8, 0.8, share) * _species.height
		var angle: float = number * _GOLDEN_ANGLE + _random.randf_range(-0.3, 0.3)
		var start: Vector3 = _on_path(trunk, start_height / top)
		var direction: Vector3 = Vector3(cos(angle), _random.randf_range(0.35, 0.9), sin(angle))
		var tip: Vector3 = _to_crown(start, direction.normalized(), 0.82)
		var middle: Vector3 = start.lerp(tip, 0.5) + Vector3.UP * start.distance_to(tip) * 0.08
		var thickness: float = _species.trunk_radius * lerpf(0.42, 0.2, share)
		_add_tube([start, middle, tip], thickness, thickness * 0.2, 5 if is_full else 3)
		tips.append(tip)
		if not is_full:
			continue
		for twig: int in 3:
			var from: Vector3 = start.lerp(tip, 0.45 + twig * 0.18)
			var heading: Vector3 = (tip - start).normalized() + _random_direction() * 0.8
			var end: Vector3 = _to_crown(from, heading.normalized(), 0.95)
			end = from.lerp(end, 0.75)
			_add_tube([from, end], thickness * 0.4, thickness * 0.1, 3)
			tips.append(end)
	var count: int = _species.cards if is_full else ceili(_species.cards * 0.3)
	var size: float = _species.card_size * (1.0 if is_full else 1.75)
	for number: int in count:
		var place: Vector3
		if number < tips.size():
			place = tips[number]
		else:
			# Gleichmäßig über die Kronenhülle, mit etwas Laub im Inneren.
			var y: float = 1.0 - 2.0 * (number + 0.5) / count
			var ring: float = sqrt(1.0 - y * y)
			var angle: float = number * _GOLDEN_ANGLE
			var depth: float = lerpf(0.62, 0.98, sqrt(_random.randf()))
			# Unregelmäßiger Umriss: große Ausbuchtungen je Himmelsrichtung.
			depth *= 1.0 + 0.14 * sin(angle * 3.0 + y * 5.0) * ring
			place = _crown_center + Vector3(
				cos(angle) * ring, y, sin(angle) * ring
			) * depth * _crown_size * Vector3(1.0, 0.95, 1.0)
		_add_card(place, size * _random.randf_range(0.8, 1.2))


## Punkt auf der Kronenhülle in Richtung [param direction], von innen gesehen.
func _to_crown(from: Vector3, direction: Vector3, share: float) -> Vector3:
	var origin: Vector3 = (from - _crown_center) / _crown_size
	var heading: Vector3 = direction / _crown_size
	var a: float = heading.length_squared()
	var b: float = origin.dot(heading)
	var c: float = origin.length_squared() - share * share
	var root: float = b * b - a * c
	if root <= 0.0:
		return from + direction * _species.crown_radius * 0.3
	return from + direction * maxf((-b + sqrt(root)) / a, _species.crown_radius * 0.2)


static func _on_path(path: PackedVector3Array, share: float) -> Vector3:
	var place: float = clampf(share, 0.0, 0.999) * (path.size() - 1)
	return path[int(place)].lerp(path[int(place) + 1], fposmod(place, 1.0))


func _random_direction() -> Vector3:
	return Vector3(
		_random.randf_range(-1.0, 1.0), _random.randf_range(-0.6, 1.0),
		_random.randf_range(-1.0, 1.0)
	).normalized()


func _add_card(center: Vector3, size: float) -> void:
	var outward: Vector3 = ((center - _crown_center) / _crown_size).normalized()
	var facing: Vector3 = (outward + _random_direction() * 0.9).normalized()
	var right: Vector3 = facing.cross(_random_direction()).normalized() * size * 0.5
	var up: Vector3 = right.cross(facing).normalized() * size * 0.5
	var normal: Vector3 = (outward + Vector3.UP * 0.25).normalized()
	var chance: float = fposmod(center.x * 12.9898 + center.y * 78.233 + center.z * 37.719, 1.0)
	var color: Color = Color(1.0, center.y / _species.height, _shade(center), chance)
	var first: int = leaves.vertices.size()
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)] as Array[Vector2]:
		var offset: Vector3 = right * (corner.x * 2.0 - 1.0) + up * (1.0 - corner.y * 2.0)
		leaves.add_vertex(
			center + offset, (normal + offset.normalized() * 0.35).normalized(), corner, color
		)
	leaves.add_triangle(first, first + 1, first + 2)
	leaves.add_triangle(first, first + 2, first + 3)


func _add_tube(path: PackedVector3Array, from: float, to: float, sides: int) -> void:
	var rings: int = path.size()
	var first: int = wood.vertices.size()
	var along: float = 0.0
	for ring: int in rings:
		var direction: Vector3 = (
			path[mini(ring + 1, rings - 1)] - path[maxi(ring - 1, 0)]
		).normalized()
		var helper: Vector3 = Vector3.RIGHT if absf(direction.y) > 0.8 else Vector3.UP
		var u: Vector3 = direction.cross(helper).normalized()
		var v: Vector3 = u.cross(direction)
		var radius: float = lerpf(from, to, ring / float(rings - 1))
		# Wurzelanlauf am Stammfuß.
		if ring == 0 and is_zero_approx(path[0].y):
			radius *= 1.45
		if ring > 0:
			along += path[ring].distance_to(path[ring - 1])
		for side: int in sides + 1:
			var angle: float = TAU * side / sides
			var normal: Vector3 = u * cos(angle) + v * sin(angle)
			wood.add_vertex(
				path[ring] + normal * radius, normal, Vector2(side / float(sides), along),
				Color(0.0, path[ring].y / _species.height, 0.75, 0.0)
			)
	for ring: int in rings - 1:
		for side: int in sides:
			var a: int = first + ring * (sides + 1) + side
			var b: int = a + sides + 1
			wood.add_triangle(a, a + 1, b + 1)
			wood.add_triangle(a, b + 1, b)


## Etagenweise hängende Zweigkarten um einen geraden Stamm.
func _build_conifer(detail: Detail) -> void:
	var is_full: bool = detail == Detail.FULL
	var height: float = _species.height
	_add_tube(
		[Vector3.ZERO, Vector3.UP * height * 0.5, Vector3.UP * height * 0.98],
		_species.trunk_radius, 0.02, 7 if is_full else 4
	)
	var levels: int = 32 if is_full else 18
	var per_level: int = 7 if is_full else 4
	for level: int in levels:
		var share: float = (level + 0.3) / levels
		var y: float = lerpf(height * _species.crown_start, height * 0.985, share)
		var reach: float = _species.crown_radius * (1.0 - pow(share, 1.15)) + 0.25
		for number: int in per_level:
			var angle: float = TAU * number / per_level + level * 1.1 + _random.randf_range(-0.2, 0.2)
			var out: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
			var length: float = reach * _random.randf_range(0.68, 1.12)
			var droop: float = lerpf(0.48, -0.3, share) + _random.randf_range(-0.12, 0.12)
			_add_bough(
				Vector3.UP * (y + _random.randf_range(-0.32, 0.32)), out, length, droop,
				length * (0.72 if is_full else 1.05)
			)


## Zweig aus zwei Flächen, die wie ein flaches Dach zur Mitte ansteigen.
func _add_bough(from: Vector3, out: Vector3, length: float, droop: float, width: float) -> void:
	var side: Vector3 = Vector3(-out.z, 0.0, out.x)
	var tip: Vector3 = from + out * length + Vector3.DOWN * droop * length
	for half: float in [-1.0, 1.0] as Array[float]:
		var edge: Vector3 = side * half * width * 0.5 + Vector3.DOWN * width * 0.13
		var normal: Vector3 = (Vector3.UP * 0.7 + out * 0.6 + side * half * 0.35).normalized()
		var first: int = leaves.vertices.size()
		var corners: PackedVector3Array = [from, tip, tip + edge, from + edge]
		for corner: int in 4:
			var is_tip: bool = corner == 1 or corner == 2
			leaves.add_vertex(
				corners[corner], normal,
				Vector2(1.0 if is_tip else 0.0, 0.5 if corner < 2 else 0.5 + half * 0.5),
				Color(0.5, corners[corner].y / _species.height, 1.0 if is_tip else 0.3, 1.0)
			)
		leaves.add_triangle(first, first + 1, first + 2)
		leaves.add_triangle(first, first + 2, first + 3)


func _build_far() -> void:
	if _species.leaf == TreeSpecies.Leaf.NEEDLE:
		var low: float = _species.height * 0.08
		_add_cone(low, _species.height * 0.62, _species.crown_radius * 0.95)
		_add_cone(_species.height * 0.36, _species.height, _species.crown_radius * 0.62)
		return
	_add_far_trunk()
	_add_blob(_crown_center, _crown_size * 0.95)


func _add_far_trunk() -> void:
	var top: float = _crown_center.y
	var radius: float = _species.trunk_radius
	var first: int = leaves.vertices.size()
	for ring: int in 2:
		for side: int in 4:
			var out: Vector3 = Vector3(cos(TAU * side / 4.0), 0.0, sin(TAU * side / 4.0))
			leaves.add_vertex(
				out * radius + Vector3.UP * top * ring, out, Vector2.ZERO, Color(0.0, 0.0, 0.7, 0.0)
			)
	for side: int in 4:
		var next: int = (side + 1) % 4
		leaves.add_triangle(first + side, first + next + 4, first + next)
		leaves.add_triangle(first + side, first + side + 4, first + next + 4)


## Unregelmäßig verbeulte Kugel aus Breiten- und Längenkreisen.
func _add_blob(center: Vector3, size: Vector3) -> void:
	const RINGS: int = 5
	const SIDES: int = 8
	var first: int = leaves.vertices.size()
	for ring: int in RINGS + 1:
		var polar: float = PI * ring / RINGS
		for side: int in SIDES:
			var angle: float = TAU * (side + 0.5 * (ring % 2)) / SIDES
			var normal: Vector3 = Vector3(
				sin(polar) * cos(angle), cos(polar), sin(polar) * sin(angle)
			)
			var bulge: float = _random.randf_range(0.86, 1.1) if ring > 0 and ring < RINGS else 1.0
			leaves.add_vertex(
				center + normal * size * bulge, normal, Vector2.ZERO,
				Color(0.0, 0.0, clampf(0.62 + normal.y * 0.4, 0.0, 1.0), 1.0)
			)
	for ring: int in RINGS:
		for side: int in SIDES:
			var next: int = (side + 1) % SIDES
			var a: int = first + ring * SIDES + side
			var b: int = first + ring * SIDES + next
			leaves.add_triangle(a, b, b + SIDES)
			leaves.add_triangle(a, b + SIDES, a + SIDES)


func _add_cone(low: float, high: float, radius: float) -> void:
	const SIDES: int = 8
	var tip: int = leaves.add_vertex(
		Vector3.UP * high, Vector3.UP, Vector2.ZERO, Color(0.0, 0.0, 1.0, 1.0)
	)
	for side: int in SIDES:
		var angle: float = TAU * side / SIDES
		var out: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var reach: float = radius * (1.0 if side % 2 == 0 else 0.78)
		leaves.add_vertex(
			out * reach + Vector3.UP * low, (out + Vector3.UP * 0.35).normalized(), Vector2.ZERO,
			Color(0.0, 0.0, 0.45, 1.0)
		)
	for side: int in SIDES:
		leaves.add_triangle(tip, tip + 1 + side, tip + 1 + (side + 1) % SIDES)
