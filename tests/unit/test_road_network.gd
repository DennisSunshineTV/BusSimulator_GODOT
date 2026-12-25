extends TestCase
## Aufbau des Straßennetzes beim Weltimport: Aufweitungen, Unterführungen, Kreuzungsflächen, Wege.


## Zwischen einem Abschnitt mit Abbiegestreifen und der freien Strecke liegt oft ein kurzer Rest.
func test_widening_passes_through_short_pieces() -> void:
	var wide: RoadSegment = RoadFixture.straight(WorldTypes.RoadClass.MAIN, Vector3.ZERO, Vector3(60, 0, 0))
	wide.width = 9.75
	var short: RoadSegment = RoadFixture.road(
		WorldTypes.RoadClass.MAIN, RoadFixture.line(Vector3(60, 0, 0), Vector3(80, 0, 0)), 1, 2
	)
	short.start_trim = 9.0
	short.end_trim = 9.0
	var open: RoadSegment = RoadFixture.road(
		WorldTypes.RoadClass.MAIN, RoadFixture.line(Vector3(80, 0, 0), Vector3(300, 0, 0)), 2, 3
	)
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
	var narrow: RoadSegment = RoadFixture.straight(
		WorldTypes.RoadClass.MOTORWAY, Vector3.ZERO, Vector3(0, 0, -300)
	)
	var wide: RoadSegment = RoadFixture.road(
		WorldTypes.RoadClass.MOTORWAY, RoadFixture.line(Vector3(0, 0, -300), Vector3(0, 0, -600)), 1, 2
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


## Über einer schräg gekreuzten Straße müssen beide Kanten der Brücke weit genug reichen.
func test_skewed_underpasses_get_longer_bridges() -> void:
	check_near(UnderpassOpener.half_span(6.0, 14.8, PI * 0.5), 6.0, 0.01, "Rechtwinklig")
	for angle: float in [0.6, 0.8, 1.2, PI - 0.8] as Array[float]:
		var half: float = UnderpassOpener.half_span(6.0, 14.8, angle)
		# Abstand der äußeren Brückenecke von der Achse der unteren Straße.
		var across: Vector2 = Vector2(sin(angle), -cos(angle))
		var nearest: float = INF
		for side: float in [-1.0, 1.0] as Array[float]:
			nearest = minf(nearest, absf(Vector2(half, side * 8.2).dot(across)))
		check(nearest > 5.99, "Winkel %.0f°: %.1f m Platz" % [rad_to_deg(angle), nearest])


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
	var road: RoadSegment = RoadFixture.straight(
		WorldTypes.RoadClass.MAIN, Vector3(-100, 0, 0), Vector3(100, 0, 0)
	)
	var path: RoadSegment = RoadFixture.road(
		WorldTypes.RoadClass.TRACK, RoadFixture.line(Vector3(3, 0.3, -60), Vector3(3, 0.3, 60)), 2, 3
	)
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
	var road: RoadSegment = RoadFixture.straight(
		WorldTypes.RoadClass.MAIN, Vector3(-100, 0, 0), Vector3(100, 0, 0)
	)
	var path: RoadSegment = RoadFixture.road(
		WorldTypes.RoadClass.TRACK, RoadFixture.line(Vector3(0, 0, 0), Vector3(80, 0, 14)), 0, 3
	)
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
	var road: RoadSegment = RoadFixture.straight(WorldTypes.RoadClass.MAIN, Vector3(-60, 5, 0), Vector3(-6, 5, 0))
	var bridge: RoadSegment = RoadFixture.road(
		WorldTypes.RoadClass.MAIN, RoadFixture.line(Vector3(-6, 5, 0), Vector3(6, 5, 0)), 1, 2
	)
	bridge.bridge = true
	var further: RoadSegment = RoadFixture.road(
		WorldTypes.RoadClass.MAIN, RoadFixture.line(Vector3(6, 5, 0), Vector3(60, 5, 0)), 2, 3
	)
	var path: RoadSegment = RoadFixture.road(
		WorldTypes.RoadClass.TRACK, RoadFixture.line(Vector3(0, 1, -60), Vector3(0, 1, 60)), 4, 5
	)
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
