extends TestCase
## Aufbau des Straßennetzes beim Weltimport: Aufweitungen, Höhenverlauf, Kreuzungsflächen, Wege.


func _road(
	road_class: WorldTypes.RoadClass, points: PackedVector3Array, start_node: int, end_node: int
) -> RoadSegment:
	var segment: RoadSegment = RoadSegment.new()
	segment.road_class = road_class
	segment.points = points
	segment.start_node = start_node
	segment.end_node = end_node
	segment.width = 6.5
	segment.lanes = 2
	segment.speed_limit = 70
	return segment


static func _line(from: Vector3, to: Vector3, step: float = 5.0) -> PackedVector3Array:
	var result: PackedVector3Array = []
	var steps: int = maxi(1, ceili(from.distance_to(to) / step))
	for index: int in steps + 1:
		result.append(from.lerp(to, index / float(steps)))
	return result


## Zwischen einem Abschnitt mit Abbiegestreifen und der freien Strecke liegt oft ein kurzer Rest.
func test_widening_passes_through_short_pieces() -> void:
	var wide: RoadSegment = _road(WorldTypes.RoadClass.MAIN, _line(Vector3.ZERO, Vector3(60, 0, 0)), 0, 1)
	wide.width = 9.75
	var short: RoadSegment = _road(WorldTypes.RoadClass.MAIN, _line(Vector3(60, 0, 0), Vector3(80, 0, 0)), 1, 2)
	short.start_trim = 9.0
	short.end_trim = 9.0
	var open: RoadSegment = _road(WorldTypes.RoadClass.MAIN, _line(Vector3(80, 0, 0), Vector3(300, 0, 0)), 2, 3)
	var segments: Array[RoadSegment] = [wide, short, open]
	TaperPlanner.plan(segments)
	TaperPlanner.settle(segments)
	check_near(short.width_at_end(false), 9.75, 0.01, "Kurzer Rest am Anfang breit")
	check_near(short.width_at_end(true), 9.75, 0.01, "Kurzer Rest am Ende breit")
	for half: float in short.halves():
		check_near(half, 4.875, 0.05, "Kurzer Rest dazwischen")
	check_near(open.width_at_end(false), 9.75, 0.01, "Freie Strecke übernimmt die Breite")
	check(open.start_taper > 20.0, "und verjüngt sich auf %.0f m" % open.start_taper)
	check_near(open.width_at_end(true), 6.5, 0.01, "Freie Strecke am Ende schmal")


func test_motorways_grow_to_the_right_only() -> void:
	var narrow: RoadSegment = _road(WorldTypes.RoadClass.MOTORWAY, _line(Vector3.ZERO, Vector3(0, 0, -300)), 0, 1)
	var wide: RoadSegment = _road(
		WorldTypes.RoadClass.MOTORWAY, _line(Vector3(0, 0, -300), Vector3(0, 0, -600)), 1, 2
	)
	narrow.width = 11.0
	wide.width = 14.75
	wide.lanes = 3
	for segment: RoadSegment in [narrow, wide] as Array[RoadSegment]:
		segment.oneway = true
	TaperPlanner.plan([narrow, wide])
	var least: float = INF
	var most: float = -INF
	for segment: RoadSegment in [narrow, wide] as Array[RoadSegment]:
		var halves: PackedFloat32Array = segment.halves()
		for index: int in halves.size():
			var left: float = segment.points[index].x - halves[index]
			least = minf(least, left)
			most = maxf(most, left)
	check(most - least < 0.05, "Linker Rand bleibt gerade (%.2f m)" % (most - least))


func _profile_along(
	profile: RoadProfile, segment: RoadSegment, ground: Callable, first: int = -1
) -> PackedInt32Array:
	var samples: PackedInt32Array = []
	for point: Vector3 in segment.points:
		var place: Vector2 = Vector2(point.x, point.z)
		if samples.is_empty() and first >= 0:
			samples.append(first)
		else:
			samples.append(profile.add_sample(place, ground.call(place) as float, segment))
		if samples.size() > 1:
			profile.connect_samples(samples[-2], samples[-1], segment)
	return samples


func test_bridges_run_straight_over_a_valley() -> void:
	var profile: RoadProfile = RoadProfile.new()
	var valley: Callable = func(place: Vector2) -> float: return -15.0 if place.x > 95.0 and place.x < 205.0 else 0.0
	var before: PackedInt32Array = _profile_along(
		profile, _road(WorldTypes.RoadClass.MAIN, _line(Vector3.ZERO, Vector3(90, 0, 0)), 0, 1), valley
	)
	var bridge: RoadSegment = _road(WorldTypes.RoadClass.MAIN, _line(Vector3(90, 0, 0), Vector3(210, 0, 0)), 1, 2)
	bridge.bridge = true
	var over: PackedInt32Array = _profile_along(profile, bridge, valley, before[-1])
	# Auf der Brücke zweigt eine Rampe ab und endet weit darüber hinaus auf dem Boden.
	var ramp: RoadSegment = _road(WorldTypes.RoadClass.LINK, _line(Vector3(150, 0, 0), Vector3(260, 0, 60)), 3, 4)
	ramp.bridge = true
	_profile_along(profile, ramp, valley, over[12])
	_profile_along(
		profile, _road(WorldTypes.RoadClass.MAIN, _line(Vector3(210, 0, 0), Vector3(300, 0, 0)), 2, 5),
		valley, over[-1]
	)
	profile.solve([])
	for height: float in profile.heights:
		if absf(height) > 1.5:
			check(false, "Höhe %.1f m statt etwa 0" % height)
			return
	check(true, "Brücke bleibt oben")


func test_the_lesser_road_gives_way_at_crossings() -> void:
	var flat: Callable = func(_place: Vector2) -> float: return 0.0
	var profile: RoadProfile = RoadProfile.new()
	var main: RoadSegment = _road(WorldTypes.RoadClass.MAIN, _line(Vector3(-300, 0, 0), Vector3(300, 0, 0)), 0, 1)
	var track: RoadSegment = _road(WorldTypes.RoadClass.TRACK, _line(Vector3(0, 0, -300), Vector3(0, 0, 300)), 2, 3)
	var upper: PackedInt32Array = _profile_along(profile, main, flat)
	var lower: PackedInt32Array = _profile_along(profile, track, flat)
	var middle: int = floori(upper.size() * 0.5)
	var crossing: RoadProfile.Crossing = RoadProfile.Crossing.new(
		[upper[middle - 1], upper[middle]], [lower[middle - 1], lower[middle]], 4.0
	)
	crossing.share_by_rank(main.rank(), track.rank())
	profile.solve([crossing])
	var top: float = profile.heights[upper[middle]]
	var bottom: float = profile.heights[lower[middle]]
	check(top - bottom > 3.6, "Lichte Höhe %.1f m" % (top - bottom))
	check(top < 1.2 and bottom < -2.4, "Hauptstraße %+.1f m, Feldweg %+.1f m" % [top, bottom])


func test_steep_ground_does_not_make_steep_roads() -> void:
	var cliff: Callable = func(place: Vector2) -> float: return 0.0 if place.x < 100.0 else 9.0
	var profile: RoadProfile = RoadProfile.new()
	var road: RoadSegment = _road(WorldTypes.RoadClass.LOCAL, _line(Vector3.ZERO, Vector3(200, 0, 0)), 0, 1)
	road.in_town = true
	var samples: PackedInt32Array = _profile_along(profile, road, cliff)
	profile.solve([])
	var steepest: float = 0.0
	for index: int in range(1, samples.size()):
		steepest = maxf(steepest, (profile.heights[samples[index]] - profile.heights[samples[index - 1]]) / 5.0)
	check(steepest < 0.18, "Größte Steigung %.0f %%" % (steepest * 100.0))
	check(profile.heights[samples[-1]] > 7.0, "Oben angekommen")


## Eine spitz abzweigende Straße liegt neben der Hauptstraße erst in deren Ebene.
func test_a_side_road_starts_level_with_the_main_road() -> void:
	var hill: Callable = func(place: Vector2) -> float: return maxf(place.y - 6.0, 0.0) * 0.25
	var profile: RoadProfile = RoadProfile.new()
	var main: RoadSegment = _road(WorldTypes.RoadClass.MAIN, _line(Vector3(-150, 0, 0), Vector3(150, 0, 0)), 0, 1)
	var along: PackedInt32Array = _profile_along(profile, main, hill)
	var side: RoadSegment = _road(WorldTypes.RoadClass.MINOR, _line(Vector3.ZERO, Vector3(120, 0, 90)), 2, 3)
	var up: PackedInt32Array = _profile_along(profile, side, hill, along[30])
	profile.solve([])
	var climb: float = 0.0
	for index: int in range(1, up.size()):
		var beside: float = side.points[index].z
		if beside < 6.0:
			check(absf(profile.heights[up[index]]) < 0.25, "%.1f m daneben: %+.2f m" % [beside, profile.heights[up[index]]])
		climb = maxf(climb, (profile.heights[up[index]] - profile.heights[up[index - 1]]) / 5.0)
	check(climb < 0.16, "Rampe steigt mit höchstens %.0f %%" % (climb * 100.0))


func test_triangle_net_fills_a_notched_outline() -> void:
	var outline: PackedVector2Array = [
		Vector2(0, 0), Vector2(20, 0), Vector2(20, 14), Vector2(11, 14), Vector2(10.5, 3), Vector2(9.5, 3),
		Vector2(9, 14), Vector2(0, 14),
	]
	var net: TriangleNet = TriangleNet.create(outline)
	for x: int in 12:
		for y: int in 9:
			net.add(Vector2(x * 1.7 + 0.7, y * 1.6 + 0.6))
	check_near(net.area(), Polygons.area(outline), 0.001, "Fläche genau gefüllt")
	check(net.points.size() > outline.size() + 70, "Punkte im Inneren: %d" % (net.points.size() - outline.size()))
	var neighbors: Dictionary[Vector2i, int] = {}
	for at: int in range(0, net.triangles.size(), 3):
		var a: Vector2 = net.points[net.triangles[at]]
		var b: Vector2 = net.points[net.triangles[at + 1]]
		var c: Vector2 = net.points[net.triangles[at + 2]]
		check((b - a).cross(c - a) > -0.0001, "Dreieck %d richtig herum" % at)
		for corner: int in 3:
			neighbors[Vector2i(net.triangles[at + corner], net.triangles[at + (corner + 1) % 3])] = (
				net.triangles[at + (corner + 2) % 3]
			)
	for index: int in outline.size():
		var next: int = (index + 1) % outline.size()
		check(
			neighbors.has(Vector2i(index, next)) != neighbors.has(Vector2i(next, index)),
			"Randkante %d bleibt erhalten" % index
		)


func test_junctions_are_level_across_the_main_road() -> void:
	var world: WorldData = load(WorldData.PATH)
	var fans: int = 0
	for junction: RoadJunction in world.junctions:
		if junction.corners.size() > 1 and junction.triangles.is_empty():
			fans += 1
	check(fans <= 3, "%d Kreuzungen ohne eigenes Dreiecksnetz" % fans)


## Ein Feldweg quert die Straße, ohne dass OpenStreetMap dort einen Knoten hat.
func test_paths_stop_at_both_road_edges() -> void:
	var road: RoadSegment = _road(WorldTypes.RoadClass.MAIN, _line(Vector3(-100, 0, 0), Vector3(100, 0, 0)), 0, 1)
	var path: RoadSegment = _road(WorldTypes.RoadClass.TRACK, _line(Vector3(3, 0.3, -60), Vector3(3, 0.3, 60)), 2, 3)
	path.width = 2.5
	var none: Array[RoadJunction] = []
	var parts: Array[RoadSegment] = PathTrimmer.new([road, path], none).trim()
	check_equal(parts.size(), 3, "Straße und zwei Wegstücke")
	for part: RoadSegment in parts.slice(1):
		var visible: RoadGeometry = RoadGeometry.create(part)
		for point: Vector3 in visible.points:
			check(absf(point.z) > 3.2, "Weg endet am Rand, nicht bei %.1f m" % point.z)
		var mouth: PackedVector3Array = part.end_mouth if part.end_trim > 0.0 else part.start_mouth
		check_equal(mouth.size(), 2, "Mündung am Fahrbahnrand")


## Ein Weg, der fast parallel in die Straße läuft, darf auf ihr keine Kante bilden.
func test_paths_duck_under_the_road_edge() -> void:
	var road: RoadSegment = _road(WorldTypes.RoadClass.MAIN, _line(Vector3(-100, 0, 0), Vector3(100, 0, 0)), 0, 1)
	var path: RoadSegment = _road(WorldTypes.RoadClass.TRACK, _line(Vector3(0, 0, 0), Vector3(80, 0, 14)), 0, 3)
	path.width = 2.0
	var none: Array[RoadJunction] = []
	var parts: Array[RoadSegment] = PathTrimmer.new([road, path], none).trim()
	var visible: RoadGeometry = RoadGeometry.create(parts[1])
	for index: int in range(1, visible.points.size()):
		if visible.points[index].z - 1.0 < 3.2:
			check(visible.points[index].y < -0.01, "Weg bei %s liegt auf der Straße" % visible.points[index])


func test_terrain_follows_roads_and_opens_underpasses() -> void:
	var raster: Raster = Raster.new(Rect2(-60, -60, 120, 120), 4.0)
	var levels: PackedFloat32Array = []
	levels.resize(raster.cell_count())
	levels.fill(3.0)
	var road: RoadSegment = _road(WorldTypes.RoadClass.MAIN, _line(Vector3(-60, 5, 0), Vector3(-6, 5, 0)), 0, 1)
	var bridge: RoadSegment = _road(WorldTypes.RoadClass.MAIN, _line(Vector3(-6, 5, 0), Vector3(6, 5, 0)), 1, 2)
	bridge.bridge = true
	var further: RoadSegment = _road(WorldTypes.RoadClass.MAIN, _line(Vector3(6, 5, 0), Vector3(60, 5, 0)), 2, 3)
	var path: RoadSegment = _road(WorldTypes.RoadClass.TRACK, _line(Vector3(0, 1, -60), Vector3(0, 1, 60)), 4, 5)
	path.width = 3.0
	var grader: RoadGrader = RoadGrader.new(raster, [road, bridge, further, path])
	var none: Array[RoadJunction] = []
	grader.grade(levels, none)
	check_equal(grader.heights.size(), levels.size(), "Jeder Rasterpunkt hat eine Höhe")
	check_near(_height(raster, grader.heights, Vector2(-40, 0)), 4.75, 0.02, "Planum unter der Straße")
	check(_height(raster, grader.heights, Vector2(-40, 48)) < 3.01, "Gelände abseits bleibt")
	check(_height(raster, grader.heights, Vector2(0, 0)) < 0.95, "Durchfahrt unter der Brücke ist frei")
	check(_height(raster, grader.heights, Vector2(0, -40)) < 0.95, "Weg liegt im Einschnitt")


static func _height(raster: Raster, heights: PackedFloat32Array, place: Vector2) -> float:
	var cell: Vector2i = Vector2i(((place - raster.origin) / raster.step).round())
	return heights[cell.y * raster.size.x + cell.x]
