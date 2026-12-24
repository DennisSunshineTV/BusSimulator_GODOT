class_name PlotPlanner
extends RefCounted
## Teilt das Bauland einer Kachel in Grundstücke auf.
##
## Grenzen verlaufen mittig zwischen benachbarten Häusern samt Nebengebäuden, parallel zu den
## Häusern. Beide Nachbarn berechnen dieselbe Linie, auch über Kachelgrenzen hinweg.


## Haus mit seinen Nebengebäuden und der Lage zur Straße.
class Household:
	extends RefCounted
	var house: BuildingData
	var buildings: Array[BuildingData] = []
	var bounds: Rect2
	## Stelle am Gehwegrand; ungültig, wenn keine Straße nah genug ist.
	var origin: Vector2
	var inward: Vector2
	var has_street: bool = false

	func add(building: BuildingData) -> void:
		buildings.append(building)
		bounds = building.bounds if buildings.size() == 1 else bounds.merge(building.bounds)


## Trennlinie; erlaubt ist die Seite mit kleinerem Wert entlang der Normalen.
class Cut:
	extends RefCounted
	var normal: Vector2
	var offset: float
	var neighbour: BuildingData


const _HOUSEHOLD_KINDS: Array[WorldTypes.BuildingKind] = [
	WorldTypes.BuildingKind.HOUSE, WorldTypes.BuildingKind.APARTMENTS,
	WorldTypes.BuildingKind.PUBLIC, WorldTypes.BuildingKind.CHURCH,
	WorldTypes.BuildingKind.INDUSTRIAL
]
const DWELLINGS: Array[WorldTypes.BuildingKind] = [
	WorldTypes.BuildingKind.HOUSE, WorldTypes.BuildingKind.APARTMENTS
]
## Entfernung, bis zu der Gebäude die Aufteilung beeinflussen.
const _SURROUNDINGS: float = 80.0
const _NEIGHBOUR_REACH: float = 40.0
const _OUTBUILDING_REACH: float = 24.0
const _STREET_REACH: float = 42.0
## Abstand der Grenze vom Gehweg.
const _WALK_GAP: float = 0.06
const _SMALLEST_AREA: float = 60.0

var _world: WorldData
var _index: WorldIndex
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _households: Array[Household] = []
var _cuts: Dictionary[String, Cut] = {}
## Straßen samt Gehwegen, Kreuzungen und Wartehäuschen als Vielecke.
var _corridors: Array[PackedVector2Array] = []
var _corridor_bounds: Array[Rect2] = []


func _init(world: WorldData, index: WorldIndex) -> void:
	_world = world
	_index = index


## Grundstücke aller Wohnhäuser, deren erste Grundrissecke in der Kachel liegt.
func plan(tile: Vector2i) -> Array[Plot]:
	var result: Array[Plot] = []
	if WorldIndex.items(_index.buildings, tile).is_empty():
		return result
	_collect_households(WorldStreamer.tile_rect(tile).grow(_SURROUNDINGS), tile)
	_collect_corridors(tile)
	for household: Household in _households:
		if (
			household.house.kind in DWELLINGS and household.has_street
			and WorldStreamer.tile_of(household.house.footprint[0]) == tile
		):
			var plot: Plot = _plan_household(household)
			if plot != null:
				result.append(plot)
	return result


func _collect_households(area: Rect2, tile: Vector2i) -> void:
	var others: Array[BuildingData] = []
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			for building: BuildingData in WorldIndex.items(_index.buildings, tile + Vector2i(x, y)):
				if not area.intersects(building.bounds):
					continue
				if building.kind in _HOUSEHOLD_KINDS:
					_households.append(_create_household(building))
				else:
					others.append(building)
	for building: BuildingData in others:
		var owner: Household = _find_owner(building)
		if owner != null:
			owner.add(building)


func _create_household(house: BuildingData) -> Household:
	var household: Household = Household.new()
	household.house = house
	household.add(house)
	var center: Vector2 = house.bounds.get_center()
	var spot: RoadSpot = _index.street_spot(center, _STREET_REACH)
	if spot == null:
		return household
	household.has_street = true
	household.origin = spot.walk_edge()
	var toward: Vector3 = spot.at(0.0, 1.0) - spot.at(0.0, 0.0)
	household.inward = Vector2(toward.x, toward.z).normalized() * signf(spot.offset)
	return household


## Nächstes Wohnhaus auf derselben Straßenseite.
func _find_owner(building: BuildingData) -> Household:
	var best: float = _OUTBUILDING_REACH
	var owner: Household = null
	var center: Vector2 = building.bounds.get_center()
	for household: Household in _households:
		if household.house.kind not in DWELLINGS or not household.has_street:
			continue
		if _rect_gap(household.house.bounds, building.bounds) >= best:
			continue
		if (center - household.origin).dot(household.inward) < 0.5:
			continue
		var pair: PackedVector2Array = closest_points(household.house.footprint, building.footprint)
		var distance: float = pair[0].distance_to(pair[1])
		if distance < best:
			best = distance
			owner = household
	return owner


static func _rect_gap(a: Rect2, b: Rect2) -> float:
	var x: float = maxf(maxf(a.position.x - b.end.x, b.position.x - a.end.x), 0.0)
	var y: float = maxf(maxf(a.position.y - b.end.y, b.position.y - a.end.y), 0.0)
	return sqrt(x * x + y * y)


## Das nächstgelegene Punktepaar zweier Vielecke.
static func closest_points(a: PackedVector2Array, b: PackedVector2Array) -> PackedVector2Array:
	var result: PackedVector2Array = [a[0], b[0]]
	var best: float = INF
	for i: int in a.size():
		for j: int in b.size():
			var pair: PackedVector2Array = Geometry2D.get_closest_points_between_segments(
				a[i - 1], a[i], b[j - 1], b[j]
			)
			var distance: float = pair[0].distance_squared_to(pair[1])
			if distance < best:
				best = distance
				result = pair
	return result


func _collect_corridors(tile: Vector2i) -> void:
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			var near: Vector2i = tile + Vector2i(x, y)
			for part: Vector3i in WorldIndex.items(_index.roads, near):
				_add_road_corridor(_index.geometries[part.x], part.y, part.z)
			for junction: RoadJunction in WorldIndex.items(_index.junctions, near):
				_add_junction_corridor(junction)
			for stop: BusStop in WorldIndex.items(_index.bus_stops, near):
				_add_stop_corridor(stop)


func _add_corridor(outline: PackedVector2Array) -> void:
	var bounds: Rect2 = Rect2(outline[0], Vector2.ZERO)
	for point: Vector2 in outline:
		bounds = bounds.expand(point)
	_corridors.append(outline)
	_corridor_bounds.append(bounds)


func _add_road_corridor(geometry: RoadGeometry, from: int, to: int) -> void:
	var segment: RoadSegment = geometry.segment
	if segment.tunnel:
		return
	var right: PackedVector2Array = []
	var left: PackedVector2Array = []
	for index: int in range(from, to + 1):
		var center: Vector2 = Vector2(geometry.points[index].x, geometry.points[index].z)
		var side: Vector2 = Vector2(geometry.sides[index].x, geometry.sides[index].z)
		right.append(center + side * (segment.width * 0.5 + segment.sidewalk_right + _WALK_GAP))
		left.append(center - side * (segment.width * 0.5 + segment.sidewalk_left + _WALK_GAP))
	left.reverse()
	right.append_array(left)
	_add_corridor(right)


func _add_junction_corridor(junction: RoadJunction) -> void:
	var outline: PackedVector2Array = []
	for point: Vector3 in junction.outline:
		outline.append(Vector2(point.x, point.z))
	_add_corridor(outline)
	for number: int in junction.corners.size():
		var corner: PackedVector3Array = junction.corners[number]
		if corner.size() < 2:
			continue
		var walks: Vector2 = junction.corner_sidewalks[number]
		var directions: PackedVector3Array = RoadLayer.corner_directions(corner)
		var inner: PackedVector2Array = []
		var outer: PackedVector2Array = []
		for index: int in corner.size():
			var width: float = lerpf(walks.x, walks.y, index / (corner.size() - 1.0)) + _WALK_GAP
			var out: Vector2 = Vector2(directions[index].x, directions[index].z)
			var at: Vector2 = Vector2(corner[index].x, corner[index].z)
			inner.append(at - out * 0.3)
			outer.append(at + out * width)
		outer.reverse()
		inner.append_array(outer)
		_add_corridor(inner)


## Platz hinter der Haltestelle für Wartehäuschen oder Bank.
func _add_stop_corridor(stop: BusStop) -> void:
	if not stop.shelter and not stop.bench or stop.facing.is_zero_approx():
		return
	var place: Vector2 = Vector2(stop.position.x, stop.position.z)
	# Entspricht der Aufstellung in PropLayer.
	var beside: Vector2 = Vector2(stop.facing.y, -stop.facing.x)
	var depth: float = 3.4 if stop.shelter else 1.6
	_add_corridor([
		place + stop.facing * 1.0 + beside * 0.2, place + stop.facing * 1.0 + beside * 5.6,
		place - stop.facing * depth + beside * 5.6, place - stop.facing * depth + beside * 0.2
	])


func _plan_household(household: Household) -> Plot:
	var plot: Plot = Plot.new()
	plot.house = household.house
	plot.buildings = household.buildings
	plot.origin = household.origin
	plot.inward = household.inward
	plot.along = Vector2(household.inward.y, -household.inward.x)
	_random.seed = household.house.variation
	var cuts: Array[Cut] = _outer_cuts(plot)
	for other: Household in _households:
		if other != household and _rect_gap(household.bounds, other.bounds) < _NEIGHBOUR_REACH:
			cuts.append(_cut_between(household, other))
	var outline: PackedVector2Array = _start_outline(plot)
	for cut: Cut in cuts:
		outline = _keep_below(outline, cut)
		if outline.size() < 3:
			return null
	outline = _without_corridors(outline, household.house.bounds.get_center())
	outline = _simplified(outline)
	if outline.size() < 3 or _area(outline) < _SMALLEST_AREA:
		return null
	plot.outline = outline
	plot.bounds = Rect2(outline[0], Vector2.ZERO)
	for point: Vector2 in outline:
		plot.bounds = plot.bounds.expand(point)
	_label_sides(plot, cuts)
	return plot


static func _start_outline(plot: Plot) -> PackedVector2Array:
	const HUGE: float = 150.0
	return [
		plot.to_world(Vector2(-HUGE, -HUGE)), plot.to_world(Vector2(HUGE, -HUGE)),
		plot.to_world(Vector2(HUGE, HUGE)), plot.to_world(Vector2(-HUGE, HUGE))
	]


static func _extent(buildings: Array[BuildingData], axis: Vector2) -> Vector2:
	var result: Vector2 = Vector2(INF, -INF)
	for building: BuildingData in buildings:
		for point: Vector2 in building.footprint:
			var at: float = point.dot(axis)
			result = Vector2(minf(result.x, at), maxf(result.y, at))
	return result


## Größte Ausdehnung, wo kein Nachbar die Grenze bestimmt.
func _outer_cuts(plot: Plot) -> Array[Cut]:
	var cuts: Array[Cut] = []
	var width: Vector2 = _extent(plot.buildings, plot.along)
	var depth: Vector2 = _extent(plot.buildings, plot.inward)
	var middle: Vector2 = plot.house.bounds.get_center()
	for direction: Vector2 in [plot.along, -plot.along, plot.inward] as Array[Vector2]:
		var is_back: bool = direction == plot.inward
		var far: float = depth.y if is_back else (width.y if direction == plot.along else -width.x)
		var margin: float = _random.randf_range(13.0, 24.0) if is_back else _random.randf_range(4.5, 10.0)
		# Äcker und Wald gehören nicht zum Garten.
		while margin > 3.0 and not _is_residential(
			middle + direction * (far + margin - middle.dot(direction))
		):
			margin -= 3.0
		var cut: Cut = Cut.new()
		cut.normal = direction
		cut.offset = far + maxf(margin, 2.0)
		cuts.append(cut)
	var front: Cut = Cut.new()
	front.normal = -plot.inward
	# Die Straße schneidet genauer; das hier begrenzt nur Fälle ohne Straße davor.
	front.offset = -plot.origin.dot(plot.inward) + 4.0
	cuts.append(front)
	return cuts


func _is_residential(place: Vector2) -> bool:
	return _world.ground_at(place) in [WorldTypes.Ground.LAWN, WorldTypes.Ground.PAVED]


## Grenze zwischen zwei Haushalten, aus Sicht des ersten.
func _cut_between(a: Household, b: Household) -> Cut:
	var is_ordered: bool = precedes(a.house, b.house)
	var first: Household = a if is_ordered else b
	var second: Household = b if is_ordered else a
	var key: String = "%d|%d" % [first.get_instance_id(), second.get_instance_id()]
	if not _cuts.has(key):
		_cuts[key] = _create_cut(first, second)
	var shared: Cut = _cuts[key]
	var cut: Cut = Cut.new()
	cut.neighbour = b.house
	cut.normal = shared.normal if is_ordered else -shared.normal
	cut.offset = shared.offset if is_ordered else -shared.offset
	return cut


## Feste Reihenfolge, damit beide Nachbarn gleich rechnen.
static func precedes(a: BuildingData, b: BuildingData) -> bool:
	if a.variation != b.variation:
		return a.variation < b.variation
	return a.footprint[0] < b.footprint[0]


static func _create_cut(a: Household, b: Household) -> Cut:
	var best: float = INF
	var pair: PackedVector2Array = [a.house.bounds.get_center(), b.house.bounds.get_center()]
	var near_a: BuildingData = a.house
	var near_b: BuildingData = b.house
	for x: BuildingData in a.buildings:
		for y: BuildingData in b.buildings:
			if _rect_gap(x.bounds, y.bounds) >= best:
				continue
			var points: PackedVector2Array = closest_points(x.footprint, y.footprint)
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
) -> Cut:
	const TOLERANCE: float = 0.12
	var cut: Cut = Cut.new()
	var gap: float = _try_cut(cut, wanted, near, far)
	if gap >= -TOLERANCE:
		return cut
	for building: BuildingData in near + far:
		var ring: PackedVector2Array = building.footprint
		for index: int in ring.size():
			var normal: Vector2 = (ring[index] - ring[index - 1]).orthogonal().normalized()
			if normal.dot(direction) < 0.0:
				normal = -normal
			var candidate: Cut = Cut.new()
			var free: float = _try_cut(candidate, normal, near, far)
			if free > gap + 0.05:
				gap = free
				cut = candidate
	return cut


## Legt die Linie in die Mitte und liefert die Breite der Lücke; negativ bei Überschneidung.
static func _try_cut(
	cut: Cut, normal: Vector2, near: Array[BuildingData], far: Array[BuildingData]
) -> float:
	var end: float = _extent(near, normal).y
	var start: float = _extent(far, normal).x
	cut.normal = normal
	cut.offset = (end + start) * 0.5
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


static func _keep_below(outline: PackedVector2Array, cut: Cut) -> PackedVector2Array:
	var result: PackedVector2Array = []
	for index: int in outline.size():
		var a: Vector2 = outline[index - 1]
		var b: Vector2 = outline[index]
		var over_a: float = a.dot(cut.normal) - cut.offset
		var over_b: float = b.dot(cut.normal) - cut.offset
		if (over_a > 0.0) != (over_b > 0.0):
			result.append(a.lerp(b, over_a / (over_a - over_b)))
		if over_b <= 0.0:
			result.append(b)
	return result


func _without_corridors(outline: PackedVector2Array, center: Vector2) -> PackedVector2Array:
	var bounds: Rect2 = Rect2(outline[0], Vector2.ZERO)
	for point: Vector2 in outline:
		bounds = bounds.expand(point)
	var result: PackedVector2Array = outline
	for index: int in _corridors.size():
		if not _corridor_bounds[index].intersects(bounds):
			continue
		var pieces: Array[PackedVector2Array] = Geometry2D.clip_polygons(result, _corridors[index])
		result = _piece_around(pieces, center)
		if result.is_empty():
			return result
	return result


## Teilstück mit dem Haus, sonst das größte.
static func _piece_around(pieces: Array[PackedVector2Array], center: Vector2) -> PackedVector2Array:
	var best: PackedVector2Array = []
	var best_area: float = 0.0
	for piece: PackedVector2Array in pieces:
		if Geometry2D.is_polygon_clockwise(piece):
			continue
		if Geometry2D.is_point_in_polygon(center, piece):
			return piece
		if _area(piece) > best_area:
			best_area = _area(piece)
			best = piece
	return best


static func _area(outline: PackedVector2Array) -> float:
	var sum: float = 0.0
	for index: int in outline.size():
		sum += outline[index - 1].cross(outline[index]) * 0.5
	return absf(sum)


## Entfernt doppelte Punkte und solche auf gerader Strecke.
static func _simplified(outline: PackedVector2Array) -> PackedVector2Array:
	var result: PackedVector2Array = []
	var count: int = outline.size()
	for index: int in count:
		var before: Vector2 = result[-1] if not result.is_empty() else outline[index - 1]
		var here: Vector2 = outline[index]
		var after: Vector2 = outline[(index + 1) % count]
		if here.distance_to(before) < 0.05:
			continue
		var bend: float = absf((here - before).normalized().cross((after - here).normalized()))
		if bend * minf(here.distance_to(before), here.distance_to(after)) > 0.02:
			result.append(here)
	return result


static func _label_sides(plot: Plot, cuts: Array[Cut]) -> void:
	for index: int in plot.outline.size():
		var side: Plot.Edge = Plot.Edge.new()
		side.from = plot.outline[index - 1]
		side.to = plot.outline[index]
		side.limit = Plot.Limit.STREET
		for cut: Cut in cuts:
			if (
				absf(side.from.dot(cut.normal) - cut.offset) < 0.08
				and absf(side.to.dot(cut.normal) - cut.offset) < 0.08
			):
				side.neighbour = cut.neighbour
				side.limit = Plot.Limit.OPEN if cut.neighbour == null else Plot.Limit.NEIGHBOUR
		plot.sides.append(side)
