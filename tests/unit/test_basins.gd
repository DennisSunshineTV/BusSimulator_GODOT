extends TestCase
## Teiche stehen voll Wasser, Klärbecken auf ebenem Boden, Rückhaltebecken sind trockene Mulden.

static var _world: WorldData
static var _index: WorldIndex


func _load_world() -> void:
	if _world == null:
		_world = load(WorldData.PATH)
		_index = WorldIndex.create(_world)


func _basins(kind: BasinData.Kind) -> Array[BasinData]:
	return _world.basins.filter(func(basin: BasinData) -> bool: return basin.kind == kind)


## Gleichmäßig verteilte Stellen in einem Becken.
func _spots(basin: BasinData, spacing: float) -> PackedVector2Array:
	var result: PackedVector2Array = []
	var steps: Vector2i = Vector2i((basin.bounds.size / spacing).ceil())
	for column: int in steps.x + 1:
		for row: int in steps.y + 1:
			var place: Vector2 = basin.bounds.position + Vector2(column, row) * spacing
			# Manches Gewässer reicht über den Rand der Welt.
			if basin.contains(place) and _world.bounds().has_point(place):
				result.append(place)
	return result


func test_every_kind_exists() -> void:
	_load_world()
	check(_basins(BasinData.Kind.POND).size() >= 12, "Teiche: %d" % _basins(BasinData.Kind.POND).size())
	check(_basins(BasinData.Kind.TANK).size() >= 5, "Klärbecken: %d" % _basins(BasinData.Kind.TANK).size())
	check(_basins(BasinData.Kind.HOLLOW).size() >= 4, "Mulden: %d" % _basins(BasinData.Kind.HOLLOW).size())


## Umlaufsinn wie bei Höfen; sonst lägen Ufer und Wände auf der falschen Seite.
func test_outward_points_away_from_the_water() -> void:
	_load_world()
	for basin: BasinData in _world.basins:
		var outward: PackedVector2Array = basin.outward()
		var wrong: int = 0
		for number: int in outward.size():
			if basin.contains(basin.outline[number] + outward[number] * 0.05):
				wrong += 1
		check(wrong == 0, "%d Richtungen am Becken %s zeigen nach innen" % [wrong, basin.bounds.get_center()])


func test_no_ground_sticks_out_of_the_ponds() -> void:
	_load_world()
	for pond: BasinData in _basins(BasinData.Kind.POND):
		var dry: int = 0
		# In einem See genügt ein weiteres Netz als in einem Gartenteich.
		var spots: PackedVector2Array = _spots(pond, maxf(1.5, sqrt(Polygons.area(pond.outline)) / 30.0))
		for place: Vector2 in spots:
			if _world.surface_height_at(place) > pond.level:
				dry += 1
		check(
			dry <= spots.size() * 0.03,
			"Teich %s: %d von %d Stellen über Wasser" % [pond.bounds.get_center().round(), dry, spots.size()]
		)


## Das Ufer liegt ringsum höher als der Spiegel, sonst liefe der Teich aus.
func test_ponds_are_held_by_their_banks() -> void:
	const BRINK: float = 0.75
	_load_world()
	for pond: BasinData in _basins(BasinData.Kind.POND):
		var outward: PackedVector2Array = pond.outward()
		var low: int = 0
		for number: int in pond.outline.size():
			var place: Vector2 = pond.outline[number] + outward[number] * BRINK
			if not _world.bounds().has_point(place):
				continue
			var height: float = _index.ground_level(WorldStreamer.tile_of(place)).height_at(place)
			if height < pond.level + 0.1 and not _is_at_stream(place):
				low += 1
		check(
			low <= pond.outline.size() * 0.06,
			"Teich %s: %d von %d Uferstellen zu niedrig" % [pond.bounds.get_center().round(), low, pond.outline.size()]
		)


## Wo ein Bach in den Teich mündet oder ihn verlässt, ist das Ufer offen.
func _is_at_stream(place: Vector2) -> bool:
	const REACH: float = 3.5
	for feature: LinearFeature in _world.linear_features:
		if feature.kind != WorldTypes.LineKind.STREAM:
			continue
		for index: int in range(1, feature.points.size()):
			var a: Vector3 = feature.points[index - 1]
			var b: Vector3 = feature.points[index]
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(place, Vector2(a.x, a.z), Vector2(b.x, b.z))
			if closest.distance_to(place) < REACH:
				return true
	return false


func test_water_covers_the_whole_pond() -> void:
	_load_world()
	for basin: BasinData in _world.basins:
		if basin.kind == BasinData.Kind.HOLLOW:
			continue
		var surfaces: WaterSurfaces = _index.water_surfaces(WorldStreamer.tile_of(basin.outline[0]))
		var area: float = 0.0
		for index: int in range(0, surfaces.water.indices.size(), 3):
			var a: Vector3 = surfaces.water.vertices[surfaces.water.indices[index]] + surfaces.origin
			var b: Vector3 = surfaces.water.vertices[surfaces.water.indices[index + 1]] + surfaces.origin
			var c: Vector3 = surfaces.water.vertices[surfaces.water.indices[index + 2]] + surfaces.origin
			var middle: Vector3 = (a + b + c) / 3.0
			if absf(middle.y - basin.level) < 0.001 and basin.contains(Vector2(middle.x, middle.z)):
				area += (c - a).cross(b - a).y * 0.5
		var wanted: float = Polygons.area(basin.outline)
		check(
			area > wanted * 0.97 and area < wanted * 1.35,
			"Becken %s: %.0f m² Wasser auf %.0f m²" % [basin.bounds.get_center().round(), area, wanted]
		)


## Kein See steht hoch über dem Land daneben.
func test_ponds_do_not_tower_over_the_land() -> void:
	const BESIDE: float = 12.0
	const DEEPEST: float = 2.5
	const MOST: float = 0.12
	_load_world()
	for pond: BasinData in _basins(BasinData.Kind.POND):
		var outward: PackedVector2Array = pond.outward()
		var low: int = 0
		for number: int in outward.size():
			var place: Vector2 = pond.outline[number] + outward[number].normalized() * BESIDE
			low += 1 if _world.height_at(place) < pond.level - DEEPEST else 0
		check(low <= outward.size() * MOST, "%s: %d von %d Uferpunkten liegen hoch über dem Land" % [
			pond.bounds.get_center().round(), low, outward.size()
		])


## Nirgends reicht Erde über die Krone, und nirgends schaut das Fundament heraus.
func test_tanks_stand_in_the_ground() -> void:
	const BESIDE: float = 0.4
	const CROWN: float = 0.35
	const FOOT: float = -2.6
	_load_world()
	for tank: BasinData in _basins(BasinData.Kind.TANK):
		var outward: PackedVector2Array = tank.outward()
		var wrong: int = 0
		for number: int in tank.outline.size():
			var ground: float = _world.surface_height_at(tank.outline[number] + outward[number] * BESIDE)
			if ground - tank.level > CROWN - 0.05 or ground - tank.level < FOOT + 0.1:
				wrong += 1
		check(wrong == 0, "Becken %s: %d Stellen falsch" % [tank.bounds.get_center().round(), wrong])


## In der Mitte einer Mulde liegt der Boden deutlich tiefer als am Rand, und dort wächst Wiese.
func test_hollows_are_dry_and_deep() -> void:
	_load_world()
	for hollow: BasinData in _basins(BasinData.Kind.HOLLOW):
		var rim: float = 0.0
		for point: Vector2 in hollow.outline:
			rim += _world.height_at(point) / hollow.outline.size()
		var floor_height: float = INF
		var grown: int = 0
		var spots: PackedVector2Array = _spots(hollow, 3.0)
		for place: Vector2 in spots:
			floor_height = minf(floor_height, _world.height_at(place))
			grown += 1 if _world.ground_at(place) != WorldTypes.Ground.WATER else 0
		check(rim - floor_height > 0.6, "Mulde %s ist %.2f m tief" % [hollow.bounds.get_center(), rim - floor_height])
		check_equal(grown, spots.size(), "Bewuchs in der Mulde %s" % hollow.bounds.get_center())


## Weder Zäune noch Höfe reichen ins Wasser.
func test_gardens_and_yards_keep_off_the_water() -> void:
	const SPECK: float = 0.5
	_load_world()
	for basin: BasinData in _world.basins:
		var tile: Vector2i = WorldStreamer.tile_of(basin.bounds.get_center())
		var outlines: Array[PackedVector2Array] = []
		for plot: Plot in _index.plots.around(tile):
			outlines.append(plot.outline)
		for yard: YardData in WorldIndex.items(_index.yards, tile):
			outlines.append(yard.outline)
		var covered: float = 0.0
		for outline: PackedVector2Array in outlines:
			for overlap: PackedVector2Array in Polygons.intersect(outline, basin.outline):
				covered += Polygons.area(overlap)
		check(covered < SPECK, "%.1f m² Garten oder Hof im Becken %s" % [covered, basin.bounds.get_center().round()])
