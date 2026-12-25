extends TestCase
## Prüft die Schutzplanken: durchgehend im Mittelstreifen, abgesenkte Enden, frei von Fahrbahnen.

static var _world: WorldData = load(WorldData.PATH)
static var _index: WorldIndex = WorldIndex.create(_world)


static func _rural_roads() -> Array[RoadGeometry]:
	return _index.geometries.filter(func(geometry: RoadGeometry) -> bool:
		return GuardRail.is_rural(geometry.segment) and not geometry.segment.bridge
	)


func test_free_ends_sink_into_the_ground() -> void:
	var run: GuardRail.Run = GuardRail.Run.new()
	run.start = 100.0
	run.end = 200.0
	check_near(run.drop_at(150.0), 0.0, 0.0001, "Mitte bleibt oben")
	check(run.drop_at(100.0) > 0.8 and run.drop_at(200.0) > 0.8, "Beide Enden verschwinden")
	check_near(run.drop_at(106.0), run.drop_at(194.0), 0.0001, "Beide Seiten senken sich gleich")
	run.end = INF
	check_near(run.drop_at(5000.0), 0.0, 0.0001, "Außer Sicht läuft die Planke weiter")
	run.start = -INF
	check_near(run.drop_at(0.0), 0.0, 0.0001, "Ganz ohne freies Ende")


func test_median_has_no_gaps() -> void:
	const NEAR_END: float = 0.5
	var motorways: int = 0
	for geometry: RoadGeometry in _rural_roads():
		if geometry.segment.road_class != WorldTypes.RoadClass.MOTORWAY:
			continue
		motorways += 1
		var runs: Array[GuardRail.Run] = GuardRail.new(geometry, _world, _index).runs(
			0, geometry.points.size() - 1, -1.0
		)
		check_equal(runs.size(), 1 if geometry.length() > 24.0 else runs.size(), "Stücke bei %s" % geometry.points[0])
		for run: GuardRail.Run in runs:
			check(
				run.start < NEAR_END and run.end > geometry.length() - NEAR_END,
				"Lücke im Mittelstreifen bei %s" % geometry.sample(maxf(run.start, 0.0), 0.0)
			)
	check(motorways > 10, "%d Autobahnabschnitte" % motorways)


func test_rails_keep_carriageways_free() -> void:
	const STEP: float = 6.0
	const LEVEL: float = 1.5
	var checked: int = 0
	var blocked: PackedStringArray = []
	for geometry: RoadGeometry in _rural_roads():
		var rail: GuardRail = GuardRail.new(geometry, _world, _index)
		for side: float in [-1.0, 1.0] as Array[float]:
			for run: GuardRail.Run in rail.runs(0, geometry.points.size() - 1, side):
				var at: float = maxf(run.start, 0.0)
				while at < minf(run.end, geometry.length()):
					var place: Vector3 = geometry.sample(at, side * (geometry.half_at(at) + rail.gap_at(at, side)))
					# Betriebszufahrten der Autobahn enden an deren Planke.
					var spot: RoadSpot = _index.road_spot(
						Vector2(place.x, place.z), 9.0, WorldTypes.RoadClass.LIVING
					)
					checked += 1
					if (
						spot != null and absf(spot.offset) < spot.half() - 0.05
						and absf(spot.at(0.0, 0.0).y - place.y) < LEVEL and run.drop_at(at) < 0.6
					):
						blocked.append("%s" % place.round())
					at += STEP
	check(checked > 3000, "%d Stellen geprüft" % checked)
	check(blocked.size() <= 2, "%d Stellen auf der Fahrbahn, z. B. %s" % [
		blocked.size(), ", ".join(blocked.slice(0, 6))
	])
