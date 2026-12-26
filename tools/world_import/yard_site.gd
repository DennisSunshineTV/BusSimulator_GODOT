class_name YardSite
extends RefCounted
## Zusammenhängende befestigte Fläche während der Planung, auch wenn sie aus mehreren
## Teilstücken besteht. Eigene Koordinaten: x längs, y quer.


## Kante am Rand der Fläche.
class Rim:
	extends RefCounted
	var from: Vector2
	var to: Vector2
	var kind: YardData.Edge
	## Angrenzende Straße aus [enum YardPlanner.Way] oder -1.
	var way: int = -1
	var out: Vector2

	func length() -> float:
		return from.distance_to(to)

	func along() -> Vector2:
		return from.direction_to(to)


var planner: YardPlanner
var pieces: Array[YardData] = []
var rims: Array[Rim] = []
var axis: Vector2 = Vector2.RIGHT
var across: Vector2 = Vector2.DOWN
var extent: Rect2
var area: float = 0.0

## Bereiche, die nicht mehr frei sind.
var _taken: PolygonIndex = PolygonIndex.new()
## Konvexe Hülle aller Teilstücke.
var _hull: PackedVector2Array = []


func _init(p_planner: YardPlanner, p_pieces: Array[YardData]) -> void:
	planner = p_planner
	pieces = p_pieces
	for piece: YardData in pieces:
		piece.update_bounds()
		area += Polygons.area(piece.outline)
		for edge: int in piece.edges.size():
			_add_rim(piece, edge)
	_orient()


## Teilstücke eines Platzes, die nur durch Nähte getrennt sind, gehören zusammen.
static func split(p_planner: YardPlanner, source: YardSiteFinder.Site) -> Array[YardSite]:
	var open: Array[int] = []
	open.assign(source.pieces)
	var result: Array[YardSite] = []
	while not open.is_empty():
		var group: Array[YardData] = []
		var next: Array[int] = [open.pop_back()]
		while not next.is_empty():
			var number: int = next.pop_back()
			var piece: YardData = p_planner.yards[number]
			group.append(piece)
			for edge: int in piece.edges.size():
				if piece.edges[edge] != YardData.Edge.SEAM:
					continue
				var middle: Vector2 = (piece.outline[edge] + piece.outline[(edge + 1) % piece.outline.size()]) * 0.5
				var other: int = p_planner.placed.find(middle + piece.outward(edge) * 0.35, number)
				if other in open:
					open.erase(other)
					next.append(other)
		result.append(YardSite.new(p_planner, group))
	return result


func _add_rim(piece: YardData, edge: int) -> void:
	var rim: Rim = Rim.new()
	rim.from = piece.outline[edge]
	rim.to = piece.outline[(edge + 1) % piece.outline.size()]
	rim.kind = piece.edges[edge] as YardData.Edge
	rim.out = piece.outward(edge)
	if rim.kind == YardData.Edge.ROAD:
		var road: int = planner.roads.find((rim.from + rim.to) * 0.5 + rim.out * 0.35)
		if road >= 0:
			rim.way = planner.roads.tags[road]
	rims.append(rim)


## Richtet die Koordinaten am kleinsten umschließenden Rechteck aus.
func _orient() -> void:
	var least: float = INF
	var best: Vector2 = axis
	for piece: YardData in pieces:
		_hull.append_array(piece.outline)
	_hull = Geometry2D.convex_hull(_hull)
	for rim: Rim in rims:
		if rim.kind == YardData.Edge.SEAM or rim.length() < 1.0:
			continue
		turn_to(rim.along())
		if extent.get_area() < least - 0.5:
			least = extent.get_area()
			best = axis if extent.size.x >= extent.size.y else axis.orthogonal()
	turn_to(best)


func turn_to(direction: Vector2) -> void:
	axis = direction
	across = -axis.orthogonal()
	extent = Rect2(Vector2(_hull[0].dot(axis), _hull[0].dot(across)), Vector2.ZERO)
	for point: Vector2 in _hull:
		extent = extent.expand(Vector2(point.dot(axis), point.dot(across)))


func to_world(local: Vector2) -> Vector2:
	return axis * local.x + across * local.y


## Rechteck in eigenen Koordinaten, ringsum um [param shrink] kleiner.
func corners(from: Vector2, to: Vector2, shrink: float = 0.0) -> PackedVector2Array:
	var low: Vector2 = from.min(to) + Vector2(shrink, shrink)
	var high: Vector2 = from.max(to) - Vector2(shrink, shrink)
	return [
		to_world(low), to_world(Vector2(high.x, low.y)), to_world(high), to_world(Vector2(low.x, high.y))
	]


func contains(place: Vector2) -> bool:
	for piece: YardData in pieces:
		if piece.contains(place):
			return true
	return false


func take(outline: PackedVector2Array) -> void:
	_taken.add(outline)


func is_taken(place: Vector2) -> bool:
	return _taken.has(place)


## Ob ein Bereich ganz auf der Fläche liegt und von nichts belegt ist.
func is_free(outline: PackedVector2Array) -> bool:
	const TOLERANCE: float = 0.08
	var rest: Array[PackedVector2Array] = [outline]
	var bounds: Rect2 = RoadCorridors.bounds_of(outline)
	for piece: YardData in pieces:
		if rest.is_empty():
			break
		if not piece.bounds.intersects(bounds):
			continue
		var outside: Array[PackedVector2Array] = []
		for part: PackedVector2Array in rest:
			outside.append_array(Geometry2D.clip_polygons(part, piece.outline))
		rest = outside
	var beyond: float = 0.0
	for part: PackedVector2Array in rest:
		beyond += Polygons.area(part)
	if beyond > TOLERANCE or is_near_building(outline, 0.0):
		return false
	for number: int in _taken.near(bounds):
		if not Geometry2D.intersect_polygons(outline, _taken.outlines[number]).is_empty():
			return false
	return true


func is_near_building(outline: PackedVector2Array, gap: float) -> bool:
	var grown: PackedVector2Array = outline
	if gap > 0.0:
		grown = Geometry2D.offset_polygon(outline, gap)[0]
	for number: int in planner.houses.near(RoadCorridors.bounds_of(grown)):
		if not Geometry2D.intersect_polygons(grown, planner.houses.outlines[number]).is_empty():
			return true
	return false


## Teilstück an einer Stelle, sonst das erste.
func piece_at(place: Vector2) -> YardData:
	for piece: YardData in pieces:
		if piece.contains(place):
			return piece
	return pieces[0]


## Ob eine Stelle in dem Streifen neben einer Fahrbahn liegt, den Zäune frei lassen.
func is_beside_road(place: Vector2) -> bool:
	return planner.roadsides.has(place)


## Ob außerhalb der Fläche etwas stehen darf: weder Straße noch Gebäude oder Nachbarhof.
func is_open_ground(place: Vector2) -> bool:
	return not (planner.roads.has(place) or planner.houses.has(place) or planner.placed.has(place))
