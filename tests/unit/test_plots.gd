extends TestCase
## Prüft Aufteilung und Gestaltung der Grundstücke an der echten Spielwelt.

const _TILES: Array[Vector2i] = [Vector2i(-10, 1), Vector2i(-10, 2), Vector2i(9, -3), Vector2i(-11, 1)]

static var _world: WorldData
static var _index: WorldIndex
static var _plots: PlotIndex


func _load_world() -> void:
	if _world == null:
		_world = load(WorldData.PATH)
		_index = WorldIndex.create(_world)
		_plots = PlotIndex.new(_world, _index)


func _all_plots() -> Array[Plot]:
	_load_world()
	var result: Array[Plot] = []
	for tile: Vector2i in _TILES:
		result.append_array(_plots.of(tile))
	return result


static func _area(outline: PackedVector2Array) -> float:
	var sum: float = 0.0
	for index: int in outline.size():
		sum += outline[index - 1].cross(outline[index]) * 0.5
	return absf(sum)


## Gemeinsame Fläche zweier Vielecke.
static func _overlap(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var sum: float = 0.0
	for piece: PackedVector2Array in Geometry2D.intersect_polygons(a, b):
		sum += _area(piece)
	return sum


func test_plots_do_not_overlap() -> void:
	var plots: Array[Plot] = _all_plots()
	check(plots.size() > 150, "Genug Grundstücke: %d" % plots.size())
	var broken: PackedStringArray = []
	for first: int in plots.size():
		for second: int in range(first + 1, plots.size()):
			if not plots[first].bounds.intersects(plots[second].bounds):
				continue
			var shared: float = _overlap(plots[first].outline, plots[second].outline)
			if shared > 1.0:
				broken.append("%.1f m² bei %s" % [shared, plots[first].house.footprint[0]])
	check(broken.size() <= 2, "Überlappungen: %s" % broken)


## Nur ineinander verschachtelte Häuser im Ortskern lassen sich nicht mit einer Linie trennen.
func test_plots_contain_their_house() -> void:
	var outside: PackedStringArray = []
	var plots: Array[Plot] = _all_plots()
	for plot: Plot in plots:
		var share: float = _overlap(plot.outline, plot.house.footprint) / _area(plot.house.footprint)
		if share < 0.9:
			outside.append("%.2f bei %s" % [share, plot.house.footprint[0]])
	check(
		outside.size() * 12 <= plots.size(),
		"%d von %d Häusern ragen hinaus: %s" % [outside.size(), plots.size(), outside]
	)


## Zwei getrennte Planungen, auch aus Sicht verschiedener Kacheln, ergeben dasselbe.
func test_design_is_repeatable() -> void:
	_load_world()
	var fresh: PlotIndex = PlotIndex.new(_world, _index)
	for tile: Vector2i in _TILES:
		var before: Array[Plot] = _plots.of(tile)
		var again: Array[Plot] = fresh.of(tile)
		check_equal(before.size(), again.size(), "Anzahl in %s" % tile)
		for number: int in mini(before.size(), again.size()):
			var a: Plot = before[number]
			var b: Plot = again[number]
			check_equal(a.outline, b.outline, "Umriss %d in %s" % [number, tile])
			check_equal(
				[a.patches.size(), a.borders.size(), a.items.size(), a.plants.size(), a.cars.size()],
				[b.patches.size(), b.borders.size(), b.items.size(), b.plants.size(), b.cars.size()],
				"Inhalt %d in %s" % [number, tile]
			)


func test_paving_and_cars_keep_buildings_free() -> void:
	var built_over: PackedVector2Array = []
	for plot: Plot in _all_plots():
		for patch: Plot.Patch in plot.patches:
			for building: BuildingData in plot.buildings:
				if building.kind == WorldTypes.BuildingKind.CANOPY:
					continue
				if _overlap(patch.corners, building.footprint) > 0.8:
					built_over.append(patch.corners[0])
		for car: Plot.Car in plot.cars:
			for building: BuildingData in plot.buildings:
				if (
					building.kind != WorldTypes.BuildingKind.CANOPY
					and Geometry2D.is_point_in_polygon(car.place, building.footprint)
				):
					built_over.append(car.place)
	check(built_over.is_empty(), "Überbaut: %s" % built_over)


## Zäune lassen Zufahrten und Gebäude frei und stehen nicht auf der Straße.
func test_fences_leave_gaps() -> void:
	var blocked: PackedVector2Array = []
	var on_road: PackedVector2Array = []
	var count: int = 0
	for plot: Plot in _all_plots():
		for border: Plot.Border in plot.borders:
			count += 1
			for share: float in [0.1, 0.5, 0.9] as Array[float]:
				var place: Vector2 = border.from.lerp(border.to, share)
				var spot: RoadSpot = _index.road_spot(place, 8.0)
				if (
					spot != null and spot.distance > 0.0 and spot.distance < spot.geometry.length()
					and absf(spot.offset) < spot.geometry.segment.width * 0.5
				):
					on_road.append(place)
				for patch: Plot.Patch in plot.patches:
					if patch.is_entry and Geometry2D.is_point_in_polygon(place, patch.corners):
						blocked.append(place)
	check(count > 200, "Genug Zäune: %d" % count)
	check(on_road.size() * 100 <= count, "Auf der Fahrbahn: %s" % on_road)
	check(blocked.size() * 100 <= count, "Versperrte Zufahrten: %s" % blocked)


func test_entries_start_at_the_street() -> void:
	var lost: int = 0
	var count: int = 0
	for plot: Plot in _all_plots():
		for patch: Plot.Patch in plot.patches:
			if not patch.is_entry:
				continue
			count += 1
			var front: Vector2 = (patch.corners[0] + patch.corners[1]) * 0.5
			var spot: RoadSpot = _index.road_spot(front, 14.0)
			if spot == null or spot.walk_edge().distance_to(front) > 3.0:
				lost += 1
	check(count > 100, "Genug Zufahrten: %d" % count)
	check(lost * 12 <= count, "%d von %d enden vor der Straße" % [lost, count])


func test_parked_cars_stand_on_the_ground() -> void:
	_load_world()
	var placer: CarPlacer = CarPlacer.new(_world, _index, _plots)
	var count: int = 0
	for tile: Vector2i in _TILES:
		var ground: GroundLevel = _index.ground_level(tile)
		for spot: CarSpot in placer.place(tile):
			count += 1
			var place: Vector2 = Vector2(spot.place.origin.x, spot.place.origin.z)
			var above: float = spot.place.origin.y - _world.surface_height_at(place)
			check(above > -0.1 and above < 1.2, "Auto %.2f m über dem Gelände bei %s" % [above, place])
			check(ground.height_at(place) < spot.place.origin.y + 0.2, "Auto versinkt bei %s" % place)
			check(spot.place.basis.y.y > 0.93, "Auto steht schräg bei %s" % place)
			check_near(spot.place.basis.determinant(), 1.0, 0.01, "Verzerrtes Auto bei %s" % place)
	check(count > 60, "Genug Autos: %d" % count)


func test_no_cars_on_bus_routes() -> void:
	_load_world()
	check(_index.bus_roads.size() > 100, "Straßen mit Linienverkehr: %d" % _index.bus_roads.size())
	var placer: CarPlacer = CarPlacer.new(_world, _index, _plots)
	for tile: Vector2i in _TILES:
		for spot: CarSpot in placer.place(tile):
			var road: RoadSpot = _index.road_spot(
				Vector2(spot.place.origin.x, spot.place.origin.z), 5.0
			)
			if road == null or absf(road.offset) > road.geometry.segment.width * 0.5:
				continue
			check(
				not _index.bus_roads.has(_index.geometries.find(road.geometry)),
				"Auto auf der Buslinie bei %s" % spot.place.origin
			)


func test_bus_routes_are_continuous() -> void:
	_load_world()
	for route: BusRoute in _world.bus_routes:
		check_equal(route.segments.size(), route.forwards.size(), "Richtungen %s" % route.name)
		var last: Vector3 = Vector3.INF
		for number: int in route.segments.size():
			var points: PackedVector3Array = _world.roads[route.segments[number]].points.duplicate()
			if route.forwards[number] == 0:
				points.reverse()
			if last != Vector3.INF:
				check(last.distance_to(points[0]) < 1.0, "Lücke in %s bei %s" % [route.name, last])
			last = points[-1]


func test_tile_cache_computes_once_and_forgets_the_oldest() -> void:
	var created: Array[Vector2i] = []
	var cache: TileCache = TileCache.new(
		func(tile: Vector2i) -> int:
			created.append(tile)
			return tile.x * 10, 3
	)
	for x: int in [1, 2, 3, 1, 1] as Array[int]:
		check_equal(cache.fetch(Vector2i(x, 0)), x * 10, "Wert %d" % x)
	check_equal(created.size(), 3, "Jede Kachel einmal berechnet")
	cache.fetch(Vector2i(4, 0))
	check_equal(cache.size(), 3, "Höchstzahl eingehalten")
	cache.fetch(Vector2i(1, 0))
	check_equal(created.size(), 4, "Zuletzt genutzte Kachel bleibt erhalten")
	cache.fetch(Vector2i(2, 0))
	check_equal(created.size(), 5, "Älteste Kachel wurde vergessen")
