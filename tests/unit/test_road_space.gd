extends TestCase
## Platz für Straßen: zwischen Häusern, am Ufer, an Zäunen vorbei und neben anderen Fahrbahnen.


static func _street(from: Vector3, to: Vector3, width: float = 5.0) -> RoadSegment:
	var segment: RoadSegment = RoadSegment.new()
	segment.road_class = WorldTypes.RoadClass.LOCAL
	segment.width = width
	segment.lanes = 2
	segment.speed_limit = 30
	var points: PackedVector3Array = []
	var steps: int = maxi(1, ceili(from.distance_to(to) / 4.0))
	for index: int in steps + 1:
		points.append(from.lerp(to, index / float(steps)))
	segment.points = points
	return segment


## Straße nach Osten zwischen zwei Hauswänden von x = 40 bis 60; Abstände von der Achse.
static func _between_houses(left: float, right: float) -> RoadSegment:
	var walls: EdgeIndex = EdgeIndex.new()
	walls.add(Vector2(40.0, -left), Vector2(60.0, -left), 0)
	walls.add(Vector2(60.0, right), Vector2(40.0, right), 1)
	var street: RoadSegment = _street(Vector3.ZERO, Vector3(100.0, 0.0, 0.0))
	RoadCenterer.new(walls).center(street, 2.7)
	return street


func test_streets_keep_off_the_houses() -> void:
	var street: RoadSegment = _between_houses(1.4, 6.0)
	for index: int in street.points.size():
		var point: Vector3 = street.points[index]
		if point.x >= 40.0 and point.x <= 60.0:
			check(point.z > 1.2, "Bei %.0f m rückt die Achse ab (%.2f m)" % [point.x, point.z])
			check(point.z < 3.4, "aber nicht bis zum Haus gegenüber (%.2f m)" % point.z)
		if index > 0:
			var step: Vector3 = point - street.points[index - 1]
			check(absf(step.z) < absf(step.x) * 0.25, "Kein Schlenker bei %.0f m" % point.x)
	check_equal(street.points[0], Vector3.ZERO, "Anfang bleibt")
	check_equal(street.points[-1], Vector3(100.0, 0.0, 0.0), "Ende bleibt")


func test_narrow_gaps_are_shared_evenly() -> void:
	var street: RoadSegment = _between_houses(0.9, 2.5)
	for point: Vector3 in street.points:
		if point.x >= 44.0 and point.x <= 56.0:
			check_near(point.z, 0.8, 0.12, "Mitte zwischen den Häusern bei %.0f m" % point.x)
	for point: Vector3 in _between_houses(4.0, 3.0).points:
		check_equal(point.z, 0.0, "Wo genug Platz ist, bleibt die Straße liegen")


func test_dead_ends_stop_at_the_shore() -> void:
	var extract: OsmExtract = OsmExtract.new()
	var lake: OsmExtract.Area = OsmExtract.Area.new()
	lake.tags = {"natural": "water"}
	lake.outer = [Vector2(50, -40), Vector2(150, -40), Vector2(150, 40), Vector2(50, 40)]
	var places: PackedVector2Array = [
		Vector2(0, 0), Vector2(30, 0), Vector2(70, 0), Vector2(90, 0), Vector2(200, 0), Vector2(90, 90),
	]
	for number: int in places.size():
		extract.positions[number + 1] = places[number]
	var ways: Array[OsmExtract.Way] = []
	for nodes: Array in [[1, 2, 3], [2, 4], [6, 4, 5]]:
		var way: OsmExtract.Way = OsmExtract.Way.new()
		way.id = ways.size() + 1
		for node: int in nodes:
			way.nodes.append(node)
		ways.append(way)
	ways[1].tags = {"bridge": "yes"}
	var trimmed: Array[OsmExtract.Way] = ShoreTrimmer.new(extract, [lake]).trim(ways)
	check_equal(trimmed.size(), 3, "Kein Weg verschwindet ganz")
	var shore: Vector2 = extract.positions[trimmed[0].nodes[-1]]
	check(shore.x > 43.5 and shore.x <= 45.0, "Der Stichweg endet vor dem Ufer, bei %.1f m" % shore.x)
	check_equal(trimmed[1].nodes.size(), 2, "Brücken führen weiter über das Wasser")
	check_equal(trimmed[2].nodes.size(), 3, "Wege durch das Wasser hindurch bleiben zusammen")


func test_fences_open_where_roads_pass() -> void:
	var none: Array[RoadJunction] = []
	var roadside: RoadsideIndex = RoadsideIndex.new([_street(Vector3(-50, 0, 0), Vector3(50, 0, 0))], none)
	var features: FeatureCollector = FeatureCollector.new(OsmExtract.new(), Rect2(-100, -100, 200, 200))
	for kind: WorldTypes.LineKind in [WorldTypes.LineKind.WALL, WorldTypes.LineKind.STREAM] as Array[WorldTypes.LineKind]:
		var line: LinearFeature = LinearFeature.new()
		line.kind = kind
		line.points = [Vector3(5, 0, -20), Vector3(5, 0, 8), Vector3(9, 0, 20)]
		features.lines.append(line)
	features.open_roads(roadside)
	check_equal(features.streams().size(), 1, "Der Bach fließt unter der Straße weiter")
	check_equal(features.lines.size(), 3, "Die Mauer steht in zwei Stücken")
	var walled: float = 0.0
	for line: LinearFeature in features.lines:
		if line.kind != WorldTypes.LineKind.WALL:
			continue
		for index: int in line.points.size():
			check(absf(line.points[index].z) > 2.6, "Lücke am Fahrbahnrand (%.2f m)" % line.points[index].z)
			if index > 0:
				walled += line.points[index].distance_to(line.points[index - 1])
	check_near(walled, 28.0 + Vector2(4.0, 12.0).length() - 5.75, 0.6, "Sonst bleibt sie ganz")


## Eine Friedhofsmauer beginnt auf der Straße, eine andere ragt nur etwas über den Fahrbahnrand.
func test_walls_along_the_road_make_room() -> void:
	var none: Array[RoadJunction] = []
	var roadside: RoadsideIndex = RoadsideIndex.new([_street(Vector3.ZERO, Vector3(60, 0, 0))], none)
	var features: FeatureCollector = FeatureCollector.new(OsmExtract.new(), Rect2())
	for points: PackedVector3Array in [
		[Vector3(20, 0, 1), Vector3(20, 0, 15)], [Vector3(5, 0, 2.2), Vector3(55, 0, 3.4)],
	] as Array[PackedVector3Array]:
		var line: LinearFeature = LinearFeature.new()
		line.kind = WorldTypes.LineKind.WALL
		line.points = points
		features.lines.append(line)
	features.open_roads(roadside)
	check_equal(features.lines.size(), 2, "Beide Mauern bleiben stehen")
	var across: PackedVector3Array = features.lines[0].points
	check(across[0].z > 2.6 and across[0].z < 3.2, "Die erste beginnt am Rand (%.2f m)" % across[0].z)
	check_equal(across[-1], Vector3(20, 0, 15), "und endet, wo sie war")
	var along: PackedVector3Array = features.lines[1].points
	for point: Vector3 in along:
		check(point.z > 2.7 and point.z < 3.41, "Die zweite rückt neben die Fahrbahn (%.2f m)" % point.z)
	check_near(along[0].distance_to(along[-1]), 50.0, 0.1, "und bleibt ganz")


func test_trees_stand_beside_the_rounded_curve() -> void:
	var bend: RoadSegment = _street(Vector3.ZERO, Vector3(10, 0, 0), 5.0)
	bend.points = [Vector3(0, 0, 0), Vector3(20, 0, 0), Vector3(38, 0, 8), Vector3(52, 0, 24)]
	var none: Array[RoadJunction] = []
	var roadside: RoadsideIndex = RoadsideIndex.new([bend], none)
	var visible: RoadGeometry = RoadGeometry.create(bend)
	for index: int in visible.points.size():
		for side: float in [-2.45, 0.6, 2.45] as Array[float]:
			var place: Vector3 = visible.points[index] + visible.sides[index] * side
			check(roadside.is_on_road(Vector2(place.x, place.z), 0.0), "Fahrbahn an Punkt %d" % index)
			var beside: Vector2 = roadside.off_roads(Vector2(place.x, place.z))
			check(not roadside.is_on_road(beside, 0.02), "Daneben an Punkt %d" % index)


func test_lanes_beside_a_road_are_found() -> void:
	var main: RoadSegment = _street(Vector3.ZERO, Vector3(100, 0, 0), 7.0)
	var ramp: RoadSegment = _street(Vector3(0, 0.1, 6), Vector3(100, 0.1, 6), 5.0)
	var above: RoadSegment = _street(Vector3(50, 6, -50), Vector3(50, 6, 50), 6.0)
	var geometries: Array[RoadGeometry] = []
	for segment: RoadSegment in [main, ramp, above] as Array[RoadSegment]:
		geometries.append(RoadGeometry.create(segment))
	var grid: RoadGrid = RoadGrid.of(geometries)
	var beside: Vector3 = Vector3(20, 0, 3.8)
	check_equal(grid.lane_at(beside, geometries[0], 1.0).geometry, geometries[1], "Rampe neben der Straße")
	check_equal(grid.lane_at(beside, geometries[1], 1.0), null, "Eigene Fahrbahn zählt nicht")
	check_equal(grid.lane_at(Vector3(50, 0, 0), geometries[0], 1.0), null, "Brücke darüber zählt nicht")
	check_equal(grid.lane_at(Vector3(50, 0, 0), geometries[0], INF).geometry, geometries[2], "außer ohne Höhengrenze")
	check_equal(grid.lane_at(Vector3(-3, 0, 0), geometries[1], 1.0), null, "Hinter dem Ende ist Schluss")
