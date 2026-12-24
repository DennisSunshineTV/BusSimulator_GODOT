extends TestCase
## Suchraster und threadeigene Weltdaten.


func test_grid_finds_what_a_full_search_finds() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 5
	var boxes: Array[Rect2] = []
	for _number: int in 400:
		boxes.append(Rect2(
			random.randf_range(-300, 300), random.randf_range(-300, 300),
			random.randf_range(0.5, 90), random.randf_range(0.5, 90)
		))
	var grid: CellGrid = CellGrid.create(boxes)
	for _number: int in 300:
		# Auch Ausschnitte neben und über dem Raster.
		var area: Rect2 = Rect2(
			random.randf_range(-500, 500), random.randf_range(-500, 500),
			random.randf_range(0.01, 160), random.randf_range(0.01, 160)
		)
		var expected: Array[int] = []
		for number: int in boxes.size():
			if boxes[number].intersects(area):
				expected.append(number)
		var found: Array[int] = []
		for number: int in grid.query(area):
			found.append(number)
		found.sort()
		if found != expected:
			check_equal(found, expected, "Treffer in %s" % area)
			return
	check(true, "Alle Ausschnitte stimmen")


func test_empty_grid_finds_nothing() -> void:
	check_equal(CellGrid.create([]).query(Rect2(0, 0, 50, 50)).size(), 0, "Treffer")


func test_road_grid_finds_the_nearest_road() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 11
	var geometries: Array[RoadGeometry] = []
	for number: int in 60:
		var segment: RoadSegment = RoadSegment.new()
		segment.road_class = (
			WorldTypes.RoadClass.LIVING if number % 3 != 0 else WorldTypes.RoadClass.SERVICE
		)
		var at: Vector3 = Vector3(random.randf_range(-200, 200), 0.0, random.randf_range(-200, 200))
		for _step: int in 5:
			segment.points.append(at)
			at += Vector3(random.randf_range(-40, 40), 0.0, random.randf_range(5, 40))
		geometries.append(RoadGeometry.create(segment))
	var grid: RoadGrid = RoadGrid.of(geometries)
	for round_number: int in 300:
		var place: Vector2 = Vector2(random.randf_range(-260, 260), random.randf_range(-260, 260))
		var lowest: WorldTypes.RoadClass = (
			WorldTypes.RoadClass.LIVING if round_number % 2 == 0 else WorldTypes.RoadClass.SERVICE
		)
		var expected: float = 70.0
		for number: int in grid.from.size():
			if geometries[grid.roads[number]].segment.road_class <= lowest:
				expected = minf(expected, _distance(grid, number, place))
		var found: int = grid.nearest(place, 70.0, lowest)
		var distance: float = _distance(grid, found, place) if found >= 0 else 70.0
		if absf(distance - expected) > 0.001:
			check_near(distance, expected, 0.001, "Abstand bei %s" % place)
			return
	check(true, "Alle Abstände stimmen")


func test_threads_get_their_own_view_of_the_world() -> void:
	var world: WorldData = WorldData.new()
	world.grid_size = Vector2i(2, 2)
	world.heights = [100, 0, 200, 0, 100, 0, 200, 0]
	world.ground = [1, 1, 1, 1]
	var here: WorldData = world.local()
	check(here != world, "Eigenes Objekt")
	check(world.local() == here, "Je Thread nur eines")
	check_near(here.height_at(Vector2(2.0, 0.0)), 1.5, 0.01, "Gleiche Höhen")
	var elsewhere: Array[WorldData] = []
	var thread: Thread = Thread.new()
	thread.start(func() -> void: elsewhere.append(world.local()))
	thread.wait_to_finish()
	check(elsewhere[0] != here and elsewhere[0] != world, "Anderer Thread, anderes Objekt")


static func _distance(grid: RoadGrid, number: int, place: Vector2) -> float:
	return Geometry2D.get_closest_point_to_segment(
		place, grid.from[number], grid.to[number]
	).distance_to(place)
