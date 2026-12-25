class_name OutlineCutter
extends RefCounted
## Schneidet, vereinigt und säubert Umrisse. Alle laufen so herum, wie [Geometry2D] äußere Umrisse
## liefert; Löcher gibt es nicht, durchlöcherte Flächen werden geteilt.


## Umlaufsinn, in dem [Geometry2D] äußere Umrisse liefert.
static func positive(outline: PackedVector2Array) -> PackedVector2Array:
	var result: PackedVector2Array = outline.duplicate()
	if Polygons.is_clockwise(result):
		result.reverse()
	return result


## Umrisse ohne die Löcher.
static func outers(parts: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	return parts.filter(
		func(part: PackedVector2Array) -> bool: return not Polygons.is_clockwise(part)
	)


## Zieht [param cut] von allen Stücken ab. Entstünde ein Loch, wird das Stück vorher geteilt.
static func without(
	parts: Array[PackedVector2Array], cut: PackedVector2Array
) -> Array[PackedVector2Array]:
	const LEAST_HOLE: float = 0.5
	var result: Array[PackedVector2Array] = []
	var open: Array[PackedVector2Array] = parts.duplicate()
	while not open.is_empty():
		var part: PackedVector2Array = open.pop_back()
		var pieces: Array[PackedVector2Array] = Geometry2D.clip_polygons(part, cut)
		var center: float = NAN
		for piece: PackedVector2Array in pieces:
			if Polygons.is_clockwise(piece) and Polygons.area(piece) > LEAST_HOLE:
				center = RoadCorridors.bounds_of(piece).get_center().x
		if is_nan(center):
			result.append_array(outers(pieces))
		else:
			open.append_array(_halved(part, center))
	return result


## Wie [method without], aber mit einem Rand um [param cut].
static func without_grown(
	parts: Array[PackedVector2Array], cut: PackedVector2Array, margin: float
) -> Array[PackedVector2Array]:
	if margin <= 0.0:
		return without(parts, cut)
	var result: Array[PackedVector2Array] = parts
	for grown: PackedVector2Array in Geometry2D.offset_polygon(cut, margin, Geometry2D.JOIN_MITER):
		result = without(result, grown)
	return result


static func _halved(outline: PackedVector2Array, x: float) -> Array[PackedVector2Array]:
	var box: Rect2 = RoadCorridors.bounds_of(outline).grow(1.0)
	var result: Array[PackedVector2Array] = []
	for side: Vector2 in [Vector2(box.position.x, x), Vector2(x, box.end.x)] as Array[Vector2]:
		var half: PackedVector2Array = [
			Vector2(side.x, box.position.y), Vector2(side.y, box.position.y),
			Vector2(side.y, box.end.y), Vector2(side.x, box.end.y)
		]
		result.append_array(outers(Geometry2D.intersect_polygons(outline, half)))
	return result


## Vereinigt zwei Umrisse, wenn sie zusammenhängen und höchstens Haarlücken einschließen.
static func joined(whole: PackedVector2Array, other: PackedVector2Array) -> PackedVector2Array:
	const LARGEST_HOLE: float = 1.0
	var result: PackedVector2Array = whole
	var count: int = 0
	for outline: PackedVector2Array in Geometry2D.merge_polygons(whole, other):
		if not Polygons.is_clockwise(outline):
			result = outline
			count += 1
		elif Polygons.area(outline) > LARGEST_HOLE:
			return whole
	return result if count == 1 else whole


## Stücke ohne Ausläufer, die schmaler als das Doppelte von [param reach] sind.
static func opened(part: PackedVector2Array, reach: float) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for core: PackedVector2Array in outers(
		Geometry2D.offset_polygon(part, -reach, Geometry2D.JOIN_MITER)
	):
		for grown: PackedVector2Array in outers(
			Geometry2D.offset_polygon(core, reach, Geometry2D.JOIN_MITER)
		):
			result.append(_with_corners(grown, part, reach))
	return result


## Beim Zurückwachsen kappt [Geometry2D] jede Ecke unter 60 Grad. Bis auf lange Spitzen werden beide
## Kanten wieder bis zu ihrem Schnittpunkt in [param source] verlängert, sonst bliebe dort eine Kerbe.
static func _with_corners(
	outline: PackedVector2Array, source: PackedVector2Array, reach: float
) -> PackedVector2Array:
	const LONGEST: float = 3.2
	const INWARD: float = 0.03
	const SHARP: float = deg_to_rad(110.0)
	var result: PackedVector2Array = []
	var count: int = outline.size()
	for index: int in count:
		var a: Vector2 = outline[index - 1]
		var b: Vector2 = outline[index]
		var before: Vector2 = a - outline[index - 2]
		var after: Vector2 = outline[(index + 1) % count] - b
		if a.distance_to(b) < reach * 2.0 and before.angle_to(after) > SHARP:
			var hit: Variant = Geometry2D.line_intersects_line(a, before, b, after)
			var corner: Vector2 = hit if hit != null else a
			if (
				maxf(corner.distance_to(a), corner.distance_to(b)) < reach * LONGEST
				and Geometry2D.is_point_in_polygon(corner.lerp((a + b) * 0.5, INWARD), source)
			):
				result.append(corner)
		result.append(b)
	return result


## Schlägt Bruchstücke unter [param least] Quadratmetern dem größten Nachbarn zu; große Stücke
## stehen vorn.
static func without_crumbs(
	parts: Array[PackedVector2Array], least: float
) -> Array[PackedVector2Array]:
	const SPECK: float = 0.02
	const OVERLAP: float = 0.02
	var sorted: Array[PackedVector2Array] = parts.duplicate()
	sorted.sort_custom(is_larger)
	var result: Array[PackedVector2Array] = []
	for part: PackedVector2Array in sorted:
		var surface: float = Polygons.area(part)
		var is_joined: bool = surface < SPECK
		if surface < least and not is_joined:
			for number: int in result.size():
				var before: float = Polygons.area(result[number])
				for grown: PackedVector2Array in Geometry2D.offset_polygon(part, OVERLAP):
					result[number] = joined(result[number], grown)
				if Polygons.area(result[number]) > before + surface * 0.5:
					is_joined = true
					break
		if not is_joined:
			result.append(part)
	return result


## Entfernt fast doppelte Punkte und solche auf gerader Strecke. Auch über viele Punkte hinweg
## weicht der Umriss nie weiter als die Toleranz ab.
static func tidied(outline: PackedVector2Array) -> PackedVector2Array:
	const TOLERANCE: float = 0.015
	var points: PackedVector2Array = _without_doubles(outline)
	var count: int = points.size()
	if count < 3:
		return points
	# Der entfernteste Punkt ist sicher eine Ecke, die Runde darf also dort beginnen.
	var start: int = 0
	for index: int in count:
		if points[0].distance_to(points[index]) > points[0].distance_to(points[start]):
			start = index
	var result: PackedVector2Array = [points[start]]
	var skipped: PackedVector2Array = []
	for step: int in range(1, count):
		var here: Vector2 = points[(start + step) % count]
		var before: Vector2 = result[-1]
		var along: Vector2 = (points[(start + step + 1) % count] - before).normalized()
		skipped.append(here)
		for point: Vector2 in skipped:
			if absf((point - before).cross(along)) > TOLERANCE:
				result.append(here)
				skipped.clear()
				break
	return result


static func _without_doubles(outline: PackedVector2Array) -> PackedVector2Array:
	const SAME: float = 0.08
	var result: PackedVector2Array = []
	for point: Vector2 in outline:
		if result.is_empty() or point.distance_to(result[-1]) >= SAME:
			result.append(point)
	while result.size() > 1 and result[-1].distance_to(result[0]) < SAME:
		result.remove_at(result.size() - 1)
	return result


static func is_larger(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	return Polygons.area(a) > Polygons.area(b)
