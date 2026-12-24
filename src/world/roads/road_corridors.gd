class_name RoadCorridors
extends RefCounted
## Grundflächen von Straßen samt Gehwegen als Vielecke, für alles, was daran angrenzt.


## Straßenstück zwischen zwei Punkten der Mittellinie; [param gap] ist der Abstand zum Gehweg.
## Mindestens [param least] Meter neben der Fahrbahn gehören dazu, auch ohne Gehweg.
static func of_road(
	geometry: RoadGeometry, from: int, to: int, gap: float, least: float = 0.0
) -> PackedVector2Array:
	var segment: RoadSegment = geometry.segment
	var right: PackedVector2Array = []
	var left: PackedVector2Array = []
	for index: int in range(from, to + 1):
		var center: Vector2 = Vector2(geometry.points[index].x, geometry.points[index].z)
		var side: Vector2 = Vector2(geometry.sides[index].x, geometry.sides[index].z)
		right.append(center + side * (geometry.halves[index] + maxf(segment.sidewalk_right + gap, least)))
		left.append(center - side * (geometry.halves[index] + maxf(segment.sidewalk_left + gap, least)))
	left.reverse()
	right.append_array(left)
	return right


## Kreuzungsfläche und die Gehwege an ihren Ecken.
static func of_junction(
	junction: RoadJunction, gap: float, least: float = 0.0
) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	var outline: PackedVector2Array = []
	for point: Vector3 in junction.outline:
		outline.append(Vector2(point.x, point.z))
	result.append(outline)
	for number: int in junction.corners.size():
		var corner: PackedVector3Array = junction.corners[number]
		if corner.size() < 2:
			continue
		var walks: Vector2 = junction.corner_sidewalks[number]
		var directions: PackedVector3Array = RoadEdge.corner_directions(corner)
		var widths: PackedFloat32Array = RoadEdge.corner_widths(corner, walks)
		var inner: PackedVector2Array = []
		var outer: PackedVector2Array = []
		for index: int in corner.size():
			var width: float = maxf(widths[index] + gap, least)
			var out: Vector2 = Vector2(directions[index].x, directions[index].z)
			var at: Vector2 = Vector2(corner[index].x, corner[index].z)
			inner.append(at - out * 0.3)
			outer.append(at + out * width)
		outer.reverse()
		inner.append_array(outer)
		result.append(inner)
	return result


static func bounds_of(outline: PackedVector2Array) -> Rect2:
	var bounds: Rect2 = Rect2(outline[0], Vector2.ZERO)
	for point: Vector2 in outline:
		bounds = bounds.expand(point)
	return bounds
