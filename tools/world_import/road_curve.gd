class_name RoadCurve
extends RefCounted
## Macht aus dem Streckenzug der Karte weiche Kurven; echte Ecken bleiben.

const _CURVE_SPACING: float = 3.0
const _STRAIGHT_SPACING: float = 6.0
## Ab diesem Knick gilt ein Punkt als Ecke und wird nicht ausgerundet.
const _CORNER_ANGLE: float = deg_to_rad(55.0)


static func is_corner(before: Vector2, corner: Vector2, after: Vector2) -> bool:
	return absf((corner - before).angle_to(after - corner)) > _CORNER_ANGLE


## Punkte zwischen den Ecken [param index] - 1 und [param index], ohne die Ecken selbst.
static func between(line: PackedVector2Array, index: int, is_closed: bool) -> PackedVector2Array:
	var a: Vector2 = line[index - 1]
	var b: Vector2 = line[index]
	var before: Vector2 = a * 2.0 - b
	var after: Vector2 = b * 2.0 - a
	if index > 1 or is_closed:
		before = _soft_neighbor(line[index - 2] if index > 1 else line[-2], a, b, before)
	if index < line.size() - 1 or is_closed:
		after = _soft_neighbor(line[index + 1] if index < line.size() - 1 else line[1], b, a, after)
	var straight: bool = (
		absf((a - before).angle_to(b - a)) < 0.02 and absf((b - a).angle_to(after - b)) < 0.02
	)
	var parts: int = ceili(a.distance_to(b) / (_STRAIGHT_SPACING if straight else _CURVE_SPACING))
	var result: PackedVector2Array = []
	for part: int in range(1, parts):
		result.append(_centripetal(before, a, b, after, part / float(parts)))
	return result


## Nachbarpunkt für die Kurve; an echten Ecken geradeaus verlängert.
static func _soft_neighbor(
	neighbor: Vector2, corner: Vector2, other: Vector2, straight: Vector2
) -> Vector2:
	if neighbor.is_equal_approx(corner) or is_corner(neighbor, corner, other):
		return straight
	return neighbor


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
