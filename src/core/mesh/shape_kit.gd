class_name ShapeKit
extends RefCounted
## Runde Grundformen für Fahrzeug- und Gerätemodelle, geschrieben in einen [SurfaceBuilder].

## Knicke bis zu diesem Winkel werden glatt schattiert.
const _SMOOTH_COSINE: float = 0.75


## Quader mit gerundeten Kanten; [param size] sind volle Kantenlängen.
static func rounded_box(
	target: SurfaceBuilder, place: Transform3D, size: Vector3, radius: float, color: Color,
	steps: int = 2, open: Vector3 = Vector3.ZERO
) -> void:
	var half: Vector3 = size * 0.5
	var r: float = minf(radius, minf(half.x, minf(half.y, half.z)))
	var core: Vector3 = half - Vector3.ONE * r
	for axis: int in 3:
		var u_axis: int = (axis + 1) % 3
		var v_axis: int = (axis + 2) % 3
		var us: PackedFloat32Array = _edge_steps(half[u_axis], r, steps)
		var vs: PackedFloat32Array = _edge_steps(half[v_axis], r, steps)
		for side: float in [-1.0, 1.0] as Array[float]:
			if open[axis] * side > 0.0:
				continue
			var first: int = target.vertices.size()
			for v: float in vs:
				for u: float in us:
					var on_cube: Vector3 = Vector3.ZERO
					on_cube[axis] = half[axis] * side
					on_cube[u_axis] = u * side
					on_cube[v_axis] = v
					var inner: Vector3 = on_cube.clamp(-core, core)
					var normal: Vector3 = (on_cube - inner).normalized()
					target.add_vertex(
						place * (inner + normal * r), (place.basis * normal).normalized(),
						Vector2(u, v), color
					)
			_add_grid(target, first, us.size(), vs.size())


static func _edge_steps(half: float, radius: float, steps: int) -> PackedFloat32Array:
	var result: PackedFloat32Array = []
	for step: int in steps + 1:
		result.append(-half + radius * step / steps)
	for step: int in range(steps, -1, -1):
		result.append(half - radius * step / steps)
	return result


## Verbindet ein Punktraster, dessen Zeilen nach oben und Spalten nach rechts laufen.
static func _add_grid(target: SurfaceBuilder, first: int, columns: int, rows: int) -> void:
	for row: int in rows - 1:
		for column: int in columns - 1:
			var at: int = first + row * columns + column
			target.add_triangle(at + columns, at + columns + 1, at + 1)
			target.add_triangle(at + columns, at + 1, at)


## Drehkörper um die y-Achse von [param place]. Das Profil (Radius, Höhe) läuft von
## oben nach unten, wenn die Außenseite sichtbar sein soll.
static func lathe(
	target: SurfaceBuilder, place: Transform3D, profile: PackedVector2Array, segments: int,
	color: Color
) -> void:
	var widest: float = 0.0
	for point: Vector2 in profile:
		widest = maxf(widest, point.x)
	segments = target.round_sides(widest, segments)
	for index: int in profile.size() - 1:
		var a: Vector2 = profile[index]
		var b: Vector2 = profile[index + 1]
		var normal: Vector2 = _profile_normal(a, b)
		var normal_a: Vector2 = normal
		var normal_b: Vector2 = normal
		if index > 0:
			normal_a = _blend(normal, _profile_normal(profile[index - 1], a))
		if index + 2 < profile.size():
			normal_b = _blend(normal, _profile_normal(b, profile[index + 2]))
		var first: int = target.vertices.size()
		for segment: int in segments + 1:
			var angle: float = TAU * segment / segments
			var ring: Vector3 = Vector3(sin(angle), 0.0, cos(angle))
			var share: float = segment / float(segments)
			for end: int in 2:
				var point: Vector2 = a if end == 0 else b
				var tilt: Vector2 = normal_a if end == 0 else normal_b
				target.add_vertex(
					place * (ring * point.x + Vector3.UP * point.y),
					(place.basis * (ring * tilt.x + Vector3.UP * tilt.y)).normalized(),
					Vector2(share, float(end)), color
				)
		for segment: int in segments:
			var at: int = first + segment * 2
			target.add_triangle(at, at + 2, at + 3)
			target.add_triangle(at, at + 3, at + 1)


static func _profile_normal(a: Vector2, b: Vector2) -> Vector2:
	var along: Vector2 = (b - a).normalized()
	return Vector2(-along.y, along.x)


static func _blend(normal: Vector2, neighbour: Vector2) -> Vector2:
	return (normal + neighbour).normalized() if normal.dot(neighbour) > _SMOOTH_COSINE else normal


## Rohr entlang eines Linienzugs, an den Enden geschlossen.
static func pipe(
	target: SurfaceBuilder, path: PackedVector3Array, radius: float, sides: int, color: Color,
	closed: bool = false
) -> void:
	var count: int = path.size()
	var first: int = target.vertices.size()
	var side: Vector3 = Vector3.ZERO
	var rings: int = count + 1 if closed else count
	for ring: int in rings:
		var index: int = ring % count
		var before: Vector3 = path[posmod(index - 1, count) if closed else maxi(index - 1, 0)]
		var after: Vector3 = path[(index + 1) % count if closed else mini(index + 1, count - 1)]
		var along: Vector3 = (after - before).normalized()
		if side == Vector3.ZERO:
			side = along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT)
		# Mitgeführter Rahmen: verdreht sich an Biegungen nicht.
		side = (side - along * side.dot(along)).normalized()
		var other: Vector3 = along.cross(side)
		for step: int in sides + 1:
			var angle: float = TAU * step / sides
			var normal: Vector3 = side * cos(angle) + other * sin(angle)
			target.add_vertex(
				path[index] + normal * radius, normal, Vector2(step / float(sides), ring), color
			)
	for ring: int in rings - 1:
		for step: int in sides:
			var at: int = first + ring * (sides + 1) + step
			target.add_triangle(at, at + sides + 2, at + 1)
			target.add_triangle(at, at + sides + 1, at + sides + 2)
	if not closed:
		_cap(target, path[0], path[0] - path[1], radius, sides, color)
		_cap(target, path[-1], path[-1] - path[-2], radius, sides, color)


static func _cap(
	target: SurfaceBuilder, center: Vector3, outward: Vector3, radius: float, sides: int, color: Color
) -> void:
	disc(target, Transform3D(_facing(outward), center), radius, sides, color)


static func _facing(direction: Vector3) -> Basis:
	var up: Vector3 = Vector3.UP if absf(direction.normalized().y) < 0.99 else Vector3.RIGHT
	return Basis.looking_at(-direction, up)


## Kreisscheibe, sichtbar aus Richtung +z von [param place].
static func disc(
	target: SurfaceBuilder, place: Transform3D, radius: float, sides: int, color: Color
) -> void:
	sides = target.round_sides(radius, sides)
	var first: int = target.add_vertex(place.origin, place.basis.z.normalized(), Vector2.ONE * 0.5, color)
	for side: int in sides + 1:
		var angle: float = TAU * side / sides
		var rim: Vector2 = Vector2(cos(angle), sin(angle))
		target.add_vertex(
			place * Vector3(rim.x * radius, rim.y * radius, 0.0), place.basis.z.normalized(),
			rim * Vector2(0.5, -0.5) + Vector2.ONE * 0.5, color
		)
	for side: int in sides:
		target.add_triangle(first, first + side + 2, first + side + 1)


## Rundet die Ecken eines Linienzugs, etwa für gebogene Haltestangen.
static func rounded_path(points: PackedVector3Array, radius: float, steps: int = 4) -> PackedVector3Array:
	var result: PackedVector3Array = [points[0]]
	for index: int in range(1, points.size() - 1):
		var corner: Vector3 = points[index]
		var before: Vector3 = points[index - 1] - corner
		var after: Vector3 = points[index + 1] - corner
		var reach: float = minf(radius, minf(before.length(), after.length()) * 0.5)
		var from: Vector3 = corner + before.normalized() * reach
		var to: Vector3 = corner + after.normalized() * reach
		for step: int in steps + 1:
			var t: float = step / float(steps)
			result.append(from.lerp(corner, t).lerp(corner.lerp(to, t), t))
	result.append(points[-1])
	return result


## Zieht ein Profil in der xy-Ebene von [param from_z] nach [param to_z]. Sichtbar ist die
## Seite, die beim Durchlaufen des Profils (von +z gesehen) links liegt.
static func extrude(
	target: SurfaceBuilder, profile: PackedVector2Array, from_z: float, to_z: float, color: Color,
	place: Transform3D = Transform3D.IDENTITY
) -> void:
	var run: float = 0.0
	for index: int in profile.size() - 1:
		var a: Vector2 = profile[index]
		var b: Vector2 = profile[index + 1]
		var normal: Vector2 = _left_of(a, b)
		var normal_a: Vector2 = normal
		var normal_b: Vector2 = normal
		if index > 0:
			normal_a = _blend(normal, _left_of(profile[index - 1], a))
		if index + 2 < profile.size():
			normal_b = _blend(normal, _left_of(b, profile[index + 2]))
		var length: float = a.distance_to(b)
		var first: int = target.vertices.size()
		for corner: int in 4:
			var is_b: bool = corner == 1 or corner == 2
			var point: Vector2 = b if is_b else a
			var tilt: Vector2 = normal_b if is_b else normal_a
			var z: float = from_z if corner < 2 else to_z
			target.add_vertex(
				place * Vector3(point.x, point.y, z),
				(place.basis * Vector3(tilt.x, tilt.y, 0.0)).normalized(),
				Vector2(z, run + (length if is_b else 0.0)), color
			)
		target.add_triangle(first, first + 1, first + 2)
		target.add_triangle(first, first + 2, first + 3)
		run += length


static func _left_of(a: Vector2, b: Vector2) -> Vector2:
	var along: Vector2 = (b - a).normalized()
	return Vector2(-along.y, along.x)
