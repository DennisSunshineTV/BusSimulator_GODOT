class_name SurfaceKit
extends RefCounted
## Freie Flächen aus einem Punktraster: Armaturenbrett, Hauben, Gehäuse, Polster.

const _TINY: float = 0.0000001


## Glatte Fläche. [param point] liefert zu Spalten- und Zeilenwert den Ort. Sichtbar ist sie von
## dort, wo die Spalten nach rechts und die Zeilen nach oben laufen. [param uv] ist wahlfrei.
static func grid(
	target: SurfaceBuilder, columns: PackedFloat32Array, rows: PackedFloat32Array, point: Callable,
	color: Color, uv: Callable = Callable()
) -> void:
	var width: int = columns.size()
	var places: PackedVector3Array = []
	for row: float in rows:
		for column: float in columns:
			var place: Vector3 = point.call(column, row)
			places.append(place)
	var is_ring: bool = _is_ring(places, width)
	var first: int = target.vertices.size()
	for index: int in places.size():
		var column: float = columns[index % width]
		var row: float = rows[floori(index / float(width))]
		var at: Vector2 = Vector2(column, row)
		if uv.is_valid():
			at = uv.call(column, row)
		target.add_vertex(places[index], _normal(places, index, width, is_ring), at, color)
	for row: int in rows.size() - 1:
		for column: int in width - 1:
			var at: int = first + row * width + column
			var above: int = at + width
			target.add_triangle(above, above + 1, at + 1)
			target.add_triangle(above, at + 1, at)


## Schließt sich jede Zeile zu einem Ring?
static func _is_ring(places: PackedVector3Array, width: int) -> bool:
	for index: int in range(0, places.size(), width):
		if places[index].distance_squared_to(places[index + width - 1]) > _TINY:
			return false
	return true


static func _normal(places: PackedVector3Array, index: int, width: int, is_ring: bool) -> Vector3:
	var column: int = index % width
	var row: int = floori(index / float(width))
	var last_row: int = floori(places.size() / float(width)) - 1
	# An Polen fällt eine Zeile zu einem Punkt zusammen; dann zählt die Nachbarzeile.
	for step: int in [0, 1, -1] as Array[int]:
		var near: int = clampi(row + step, 0, last_row)
		var left: int = maxi(column - 1, 0)
		var right: int = mini(column + 1, width - 1)
		if is_ring:
			left = posmod(column - 1, width - 1)
			right = (column + 1) % (width - 1)
		var along: Vector3 = places[near * width + right] - places[near * width + left]
		var upward: Vector3 = (
			places[mini(row + 1, last_row) * width + column] - places[maxi(row - 1, 0) * width + column]
		)
		var normal: Vector3 = along.cross(upward)
		if normal.length_squared() > _TINY * _TINY:
			return normal.normalized()
	return Vector3.UP


## Gleichmäßige Werte von 0 bis 1.
static func steps(count: int) -> PackedFloat32Array:
	var result: PackedFloat32Array = []
	for step: int in count + 1:
		result.append(step / float(count))
	return result


## Glatte Kurve durch Stützpunkte (x aufsteigend): y zu einem x.
static func curve_at(points: PackedVector2Array, x: float) -> float:
	var last: int = points.size() - 1
	if x <= points[0].x:
		return points[0].y
	if x >= points[last].x:
		return points[last].y
	var index: int = 0
	while points[index + 1].x < x:
		index += 1
	var a: Vector2 = points[index]
	var b: Vector2 = points[index + 1]
	var before: Vector2 = points[index - 1] if index > 0 else a - (b - a)
	var after: Vector2 = points[index + 2] if index + 2 <= last else b + (b - a)
	var value: float = cubic_interpolate_in_time(
		a.y, b.y, before.y, after.y, (x - a.x) / (b.x - a.x), b.x - a.x, before.x - a.x, after.x - a.x
	)
	# Kein Überschwingen über die Stützpunkte hinaus.
	return clampf(value, minf(a.y, b.y), maxf(a.y, b.y))


## Glatte Bahn durch Stützpunkte zu einem Anteil von 0 bis 1.
static func path_at(points: PackedVector3Array, share: float) -> Vector3:
	var last: int = points.size() - 1
	var at: float = clampf(share, 0.0, 1.0) * last
	var index: int = mini(floori(at), last - 1)
	var before: Vector3 = points[maxi(index - 1, 0)]
	var after: Vector3 = points[mini(index + 2, last)]
	return points[index].cubic_interpolate(points[index + 1], before, after, at - index)


## Punkt auf einer Superellipse mit den Halbachsen [param half]; [param power] 2 ist eine Ellipse,
## größere Werte werden kantiger.
static func superellipse(angle: float, half: Vector2, power: float) -> Vector2:
	var turn: Vector2 = Vector2.from_angle(angle)
	return Vector2(
		signf(turn.x) * pow(absf(turn.x), 2.0 / power) * half.x,
		signf(turn.y) * pow(absf(turn.y), 2.0 / power) * half.y
	)


## Geschlossener weicher Körper: Superellipsoid mit den vollen Maßen [param size].
static func pebble(
	target: SurfaceBuilder, place: Transform3D, size: Vector3, power: float, color: Color,
	columns: int = 24, rows: int = 12
) -> void:
	var half: Vector3 = size * 0.5
	grid(
		target, steps(columns), steps(rows),
		func(column: float, row: float) -> Vector3:
			var height: Vector2 = superellipse((row - 0.5) * PI, Vector2.ONE, power)
			var ring: Vector2 = superellipse(column * TAU, Vector2.ONE, power)
			return place * Vector3(
				ring.x * height.x * half.x, height.y * half.y, -ring.y * height.x * half.z
			),
		color
	)
