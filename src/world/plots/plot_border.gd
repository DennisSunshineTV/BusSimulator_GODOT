class_name PlotBorder
extends RefCounted
## Grenze eines Grundstücks. Erlaubt ist die Seite mit kleinerem Wert entlang der Normalen.
##
## Zwischen zwei Häusern verläuft sie mittig in der Lücke und parallel zu ihnen. Beide Nachbarn
## berechnen dieselbe Linie, auch über Kachelgrenzen hinweg.

var normal: Vector2
var offset: float
var neighbour: BuildingData


## Feste Reihenfolge, damit beide Nachbarn gleich rechnen.
static func precedes(a: BuildingData, b: BuildingData) -> bool:
	if a.variation != b.variation:
		return a.variation < b.variation
	return a.footprint[0] < b.footprint[0]


## Grenze zwischen zwei Haushalten; erlaubt ist die Seite des ersten.
static func between(a: Household, b: Household) -> PlotBorder:
	var best: float = INF
	var pair: PackedVector2Array = [a.house.bounds.get_center(), b.house.bounds.get_center()]
	var near_a: BuildingData = a.house
	var near_b: BuildingData = b.house
	for x: BuildingData in a.buildings:
		for y: BuildingData in b.buildings:
			if Polygons.box_gap(x.bounds, y.bounds) >= best:
				continue
			var points: PackedVector2Array = Polygons.closest_points(x.footprint, y.footprint)
			var distance: float = points[0].distance_to(points[1])
			if distance < best:
				best = distance
				pair = points
				near_a = x
				near_b = y
	var direction: Vector2 = pair[1] - pair[0]
	if direction.length() < 0.4:
		direction = near_b.bounds.get_center() - near_a.bounds.get_center()
	return _separate(
		_aligned(direction.normalized(), a, b), direction, [near_a, a.house], [near_b, b.house]
	)


## Trennlinie mitten in der Lücke. Schneidet die gewünschte Richtung in ein Gebäude, wird eine
## Hauskante gesucht, entlang der beide Seiten frei bleiben.
static func _separate(
	wanted: Vector2, direction: Vector2, near: Array[BuildingData], far: Array[BuildingData]
) -> PlotBorder:
	const TOLERANCE: float = 0.12
	var border: PlotBorder = PlotBorder.new()
	var gap: float = _center(border, wanted, near, far)
	if gap >= -TOLERANCE:
		return border
	for building: BuildingData in near + far:
		var ring: PackedVector2Array = building.footprint
		for index: int in ring.size():
			var across: Vector2 = (ring[index] - ring[index - 1]).orthogonal().normalized()
			if across.dot(direction) < 0.0:
				across = -across
			var candidate: PlotBorder = PlotBorder.new()
			var free: float = _center(candidate, across, near, far)
			if free > gap + 0.05:
				gap = free
				border = candidate
	return border


## Legt die Linie in die Mitte und liefert die Breite der Lücke; negativ bei Überschneidung.
static func _center(
	border: PlotBorder, across: Vector2, near: Array[BuildingData], far: Array[BuildingData]
) -> float:
	var end: float = extent(near, across).y
	var start: float = extent(far, across).x
	border.normal = across
	border.offset = (end + start) * 0.5
	return start - end


## Dreht die Grenze parallel zur Straße oder senkrecht dazu, je nachdem, was näher liegt.
static func _aligned(direction: Vector2, a: Household, b: Household) -> Vector2:
	var best: Vector2 = Vector2.ZERO
	for household: Household in [a, b] as Array[Household]:
		if not household.has_street:
			continue
		for axis: Vector2 in [household.inward, household.inward.orthogonal()] as Array[Vector2]:
			var pointed: Vector2 = axis * signf(axis.dot(direction))
			if pointed.dot(direction) > best.dot(direction):
				best = pointed
	if best.is_zero_approx():
		return direction
	# Leicht verschieden ausgerichtete Nachbarn treffen sich in der Mitte.
	var sum: Vector2 = Vector2.ZERO
	for household: Household in [a, b] as Array[Household]:
		if not household.has_street:
			continue
		for axis: Vector2 in [household.inward, household.inward.orthogonal()] as Array[Vector2]:
			var pointed: Vector2 = axis * signf(axis.dot(best))
			if pointed.dot(best) > 0.9:
				sum += pointed
	return sum.normalized()


## Kleinster und größter Wert der Grundrisse entlang [param axis].
static func extent(buildings: Array[BuildingData], axis: Vector2) -> Vector2:
	var result: Vector2 = Vector2(INF, -INF)
	for building: BuildingData in buildings:
		for point: Vector2 in building.footprint:
			var at: float = point.dot(axis)
			result = Vector2(minf(result.x, at), maxf(result.y, at))
	return result


## Teil des Umrisses auf der erlaubten Seite.
func clip(outline: PackedVector2Array) -> PackedVector2Array:
	var result: PackedVector2Array = []
	for index: int in outline.size():
		var a: Vector2 = outline[index - 1]
		var b: Vector2 = outline[index]
		var over_a: float = a.dot(normal) - offset
		var over_b: float = b.dot(normal) - offset
		if (over_a > 0.0) != (over_b > 0.0):
			result.append(a.lerp(b, over_a / (over_a - over_b)))
		if over_b <= 0.0:
			result.append(b)
	return result
