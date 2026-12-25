class_name PlotPlanner
extends RefCounted
## Teilt das Bauland einer Kachel in Grundstücke auf. Zwischen Nachbarn gilt [PlotBorder]; Straßen,
## Höfe und Gewässer bleiben ausgespart.

const _HOUSEHOLD_KINDS: Array[WorldTypes.BuildingKind] = [
	WorldTypes.BuildingKind.HOUSE, WorldTypes.BuildingKind.APARTMENTS,
	WorldTypes.BuildingKind.PUBLIC, WorldTypes.BuildingKind.CHURCH,
	WorldTypes.BuildingKind.INDUSTRIAL
]
## Entfernung, bis zu der Gebäude die Aufteilung beeinflussen.
const _SURROUNDINGS: float = 80.0
const _NEIGHBOUR_REACH: float = 40.0
const _OUTBUILDING_REACH: float = 24.0
## Abstand der Grenze vom Gehweg und vom Ufer.
const _WALK_GAP: float = 0.06
const _SHORE_GAP: float = 1.6
const _SMALLEST_AREA: float = 60.0

var _world: WorldData
var _index: WorldIndex
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _households: Array[Household] = []
var _borders: Dictionary[String, PlotBorder] = {}
## Straßen samt Gehwegen, Kreuzungen, Wartehäuschen, Höfe und Gewässer als Vielecke.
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
			household.house.kind in WorldTypes.DWELLINGS and household.has_street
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
					_households.append(Household.create(building, _index))
				else:
					others.append(building)
	for building: BuildingData in others:
		var owner: Household = _find_owner(building)
		if owner != null:
			owner.add(building)


## Nächstes Wohnhaus auf derselben Straßenseite.
func _find_owner(building: BuildingData) -> Household:
	var best: float = _OUTBUILDING_REACH
	var owner: Household = null
	var center: Vector2 = building.bounds.get_center()
	for household: Household in _households:
		if household.house.kind not in WorldTypes.DWELLINGS or not household.has_street:
			continue
		if Polygons.box_gap(household.house.bounds, building.bounds) >= best:
			continue
		if (center - household.origin).dot(household.inward) < 0.5:
			continue
		var pair: PackedVector2Array = Polygons.closest_points(household.house.footprint, building.footprint)
		var distance: float = pair[0].distance_to(pair[1])
		if distance < best:
			best = distance
			owner = household
	return owner


func _collect_corridors(tile: Vector2i) -> void:
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			var near: Vector2i = tile + Vector2i(x, y)
			for part: Vector3i in WorldIndex.items(_index.roads, near):
				var geometry: RoadGeometry = _index.geometries[part.x]
				if not geometry.segment.tunnel:
					_add_corridor(RoadCorridors.of_road(geometry, part.y, part.z, _WALK_GAP))
			for junction: RoadJunction in WorldIndex.items(_index.junctions, near):
				for outline: PackedVector2Array in RoadCorridors.of_junction(junction, _WALK_GAP):
					_add_corridor(outline)
			for platform: StopPlatform in WorldIndex.items(_index.platforms, near):
				for outline: PackedVector2Array in platform.areas(_WALK_GAP):
					_add_corridor(outline)
			for yard: YardData in WorldIndex.items(_index.yards, near):
				if yard.outline not in _corridors:
					_add_corridor(yard.outline)
			for basin: BasinData in WorldIndex.items(_index.basins, near):
				for outline: PackedVector2Array in Polygons.offset(basin.outline, _SHORE_GAP):
					if outline not in _corridors:
						_add_corridor(outline)


func _add_corridor(outline: PackedVector2Array) -> void:
	_corridors.append(outline)
	_corridor_bounds.append(RoadCorridors.bounds_of(outline))


func _plan_household(household: Household) -> Plot:
	var plot: Plot = Plot.new()
	plot.house = household.house
	plot.buildings = household.buildings
	plot.origin = household.origin
	plot.inward = household.inward
	plot.along = Vector2(household.inward.y, -household.inward.x)
	_random.seed = household.house.variation
	var borders: Array[PlotBorder] = _outer_borders(plot)
	for other: Household in _households:
		if other != household and Polygons.box_gap(household.bounds, other.bounds) < _NEIGHBOUR_REACH:
			borders.append(_border_between(household, other))
	var outline: PackedVector2Array = _start_outline(plot)
	for border: PlotBorder in borders:
		outline = border.clip(outline)
		if outline.size() < 3:
			return null
	outline = _without_corridors(outline, household.house.bounds.get_center())
	outline = _simplified(outline)
	if outline.size() < 3 or Polygons.area(outline) < _SMALLEST_AREA:
		return null
	plot.outline = outline
	plot.bounds = Rect2(outline[0], Vector2.ZERO)
	for point: Vector2 in outline:
		plot.bounds = plot.bounds.expand(point)
	_label_sides(plot, borders)
	return plot


static func _start_outline(plot: Plot) -> PackedVector2Array:
	const HUGE: float = 150.0
	return [
		plot.to_world(Vector2(-HUGE, -HUGE)), plot.to_world(Vector2(HUGE, -HUGE)),
		plot.to_world(Vector2(HUGE, HUGE)), plot.to_world(Vector2(-HUGE, HUGE))
	]


## Größte Ausdehnung, wo kein Nachbar die Grenze bestimmt.
func _outer_borders(plot: Plot) -> Array[PlotBorder]:
	var borders: Array[PlotBorder] = []
	var width: Vector2 = PlotBorder.extent(plot.buildings, plot.along)
	var depth: Vector2 = PlotBorder.extent(plot.buildings, plot.inward)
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
		var border: PlotBorder = PlotBorder.new()
		border.normal = direction
		border.offset = far + maxf(margin, 2.0)
		borders.append(border)
	var front: PlotBorder = PlotBorder.new()
	front.normal = -plot.inward
	# Die Straße schneidet genauer; das hier begrenzt nur Fälle ohne Straße davor.
	front.offset = -plot.origin.dot(plot.inward) + 4.0
	borders.append(front)
	return borders


func _is_residential(place: Vector2) -> bool:
	return _world.ground_at(place) in [WorldTypes.Ground.LAWN, WorldTypes.Ground.PAVED]


## Grenze zwischen zwei Haushalten, aus Sicht des ersten.
func _border_between(a: Household, b: Household) -> PlotBorder:
	var is_ordered: bool = PlotBorder.precedes(a.house, b.house)
	var first: Household = a if is_ordered else b
	var second: Household = b if is_ordered else a
	var key: String = "%d|%d" % [first.get_instance_id(), second.get_instance_id()]
	if not _borders.has(key):
		_borders[key] = PlotBorder.between(first, second)
	var shared: PlotBorder = _borders[key]
	var border: PlotBorder = PlotBorder.new()
	border.neighbour = b.house
	border.normal = shared.normal if is_ordered else -shared.normal
	border.offset = shared.offset if is_ordered else -shared.offset
	return border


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
		if Polygons.is_clockwise(piece):
			continue
		if Geometry2D.is_point_in_polygon(center, piece):
			return piece
		if Polygons.area(piece) > best_area:
			best_area = Polygons.area(piece)
			best = piece
	return best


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


static func _label_sides(plot: Plot, borders: Array[PlotBorder]) -> void:
	for index: int in plot.outline.size():
		var side: Plot.Edge = Plot.Edge.new()
		side.from = plot.outline[index - 1]
		side.to = plot.outline[index]
		side.limit = Plot.Limit.STREET
		for border: PlotBorder in borders:
			if (
				absf(side.from.dot(border.normal) - border.offset) < 0.08
				and absf(side.to.dot(border.normal) - border.offset) < 0.08
			):
				side.neighbour = border.neighbour
				side.limit = Plot.Limit.OPEN if border.neighbour == null else Plot.Limit.NEIGHBOUR
		plot.sides.append(side)
