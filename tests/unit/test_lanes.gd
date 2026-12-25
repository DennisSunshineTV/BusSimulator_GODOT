extends TestCase
## Fahrstreifen, Aufweitungen, Pfeile und die Fahrlinien der Busse.

## Die Ausführungen mit einer Tür weniger fahren genauso.
const _LAYOUTS: Array[BusSpec.Id] = [
	BusSpec.Id.SOLO, BusSpec.Id.ARTICULATED, BusSpec.Id.DOUBLE_ARTICULATED, BusSpec.Id.COACH,
]


func _road(width: float = 6.5, length: float = 200.0) -> RoadSegment:
	var segment: RoadSegment = RoadSegment.new()
	segment.road_class = WorldTypes.RoadClass.MAIN
	segment.width = width
	segment.lanes = 2
	segment.speed_limit = 100
	var steps: int = ceili(length / 5.0)
	for step: int in steps + 1:
		segment.points.append(Vector3(0.0, 0.0, -length * step / steps))
	return segment


func test_a_turning_lane_opens_between_the_inner_lines() -> void:
	var segment: RoadSegment = _road()
	check_equal(RoadLanes.inner_lines(segment, 3.25), Vector2.ZERO, "Ohne Aufweitung eine Mittellinie")
	var inner: Vector2 = RoadLanes.inner_lines(segment, 4.875)
	check_near(inner.x, -1.625, 0.001, "Linke innere Linie")
	check_near(inner.y, 1.625, 0.001, "Rechte innere Linie")
	check_equal(RoadLanes.middle_of(segment), RoadLanes.Middle.CLOSED, "Ohne Pfeile eine Sperrfläche")
	segment.arrows_forward = [WorldTypes.Arrow.LEFT, WorldTypes.Arrow.THROUGH]
	check_equal(RoadLanes.middle_of(segment), RoadLanes.Middle.FORWARD, "Abbiegestreifen")
	check_near(RoadLanes.bus_offset(segment, 4.875, true, true), 0.0, 0.001, "Linksabbieger in der Mitte")
	check_near(RoadLanes.bus_offset(segment, 4.875, true, false), 3.25, 0.001, "Geradeaus rechts daneben")
	check(RoadLanes.bus_offset(segment, 4.875, false, true) < -2.5, "Gegenrichtung ohne Abbiegestreifen")


func test_motorway_lanes_count_from_the_left_edge() -> void:
	var segment: RoadSegment = _road(11.0)
	segment.road_class = WorldTypes.RoadClass.MOTORWAY
	segment.oneway = true
	var half: float = 5.5
	var lanes: PackedFloat32Array = RoadLanes.centers(segment, half, true)
	check_near(lanes[0], -half + RoadLanes.MOTORWAY_STRIP + RoadLanes.MOTORWAY_LANE * 0.5, 0.001, "Überholspur")
	check_near(lanes[1] - lanes[0], RoadLanes.MOTORWAY_LANE, 0.001, "Spurabstand")
	check_near(half - lanes[1] - RoadLanes.MOTORWAY_LANE * 0.5, RoadLanes.MOTORWAY_SHOULDER, 0.001, "Standstreifen")


func test_the_road_widens_gradually() -> void:
	var segment: RoadSegment = _road()
	segment.end_width = 9.75
	segment.end_taper = 50.0
	segment.end_trim = 10.0
	var geometry: RoadGeometry = RoadGeometry.create(segment)
	check_near(geometry.half_at(0.0), 3.25, 0.001, "Anfang schmal")
	check_near(geometry.half_at(geometry.length()), 4.875, 0.001, "Ende breit")
	check_near(geometry.half_at(geometry.length() - 50.0), 3.25, 0.001, "Beginn der Aufweitung")
	for index: int in range(1, geometry.halves.size()):
		var growth: float = geometry.halves[index] - geometry.halves[index - 1]
		var length: float = geometry.distances[index] - geometry.distances[index - 1]
		if growth < -0.0001 or growth > length * 0.06 + 0.001:
			check(false, "Sprung um %.2f m auf %.1f m" % [growth, length])
			return
	check(true, "Keine Sprünge")


func test_short_pieces_between_junctions_stay_clear() -> void:
	var segment: RoadSegment = _road(6.5, 20.0)
	segment.start_width = 9.75
	segment.end_width = 9.75
	segment.start_taper = 20.0
	segment.end_taper = 20.0
	var long: float = RoadMarkings.of_road(RoadGeometry.create(segment))
	check_equal(long, RoadMarkings.code(RoadMarkings.Style.RURAL, RoadLanes.Middle.CLOSED), "Langes Stück")
	segment.start_trim = 8.0
	segment.end_trim = 8.0
	var short: float = RoadMarkings.of_road(RoadGeometry.create(segment))
	check_equal(short, RoadMarkings.code(RoadMarkings.Style.RURAL, RoadLanes.Middle.OPEN), "Kurzer Rest")


func test_arrows_face_the_sky_on_their_lane() -> void:
	var segment: RoadSegment = _road(9.75)
	segment.lanes = 3
	segment.arrows_backward = [WorldTypes.Arrow.LEFT, WorldTypes.Arrow.THROUGH_RIGHT]
	var geometry: RoadGeometry = RoadGeometry.create(segment)
	var site: PropLayer.Site = PropLayer.Site.new(Vector3.ZERO)
	LaneArrows.new(site, geometry).add(0, geometry.points.size() - 1)
	check(site.markings.indices.size() > 60, "Pfeile gezeichnet")
	check_equal(MeshCheck.flipped_share(site.markings), 0.0, "Pfeile von oben sichtbar")
	for vertex: Vector3 in site.markings.vertices:
		if absf(vertex.x) > 4.6 or vertex.x > 1.2:
			check(false, "Pfeil neben dem Fahrstreifen bei %s" % vertex)
			return
	check(true, "Pfeile auf der eigenen Fahrbahnhälfte")


## Kein Bogen einer Linie ist enger als der Wendekreis.
func test_no_line_turns_too_tightly() -> void:
	const TIGHTEST: float = 6.9
	for route: LineRoute in LineNetwork.shared().routes:
		for at: int in range(4, floori(route.stops[-1].distance)):
			var radius: float = _radius(
				_flat(route.point_at(at - 3.0)), _flat(route.point_at(at)), _flat(route.point_at(at + 3.0))
			)
			if radius < TIGHTEST:
				check(false, "%s: Radius %.1f m bei %d m" % [route.title(), radius, at])
	check(LineNetwork.shared().routes.size() == 12, "Alle Richtungen geprüft")


## Fährt jede Linie bis zur letzten Haltestelle mit jedem Bus ab: Auch die Räder der hinteren Wagen
## bleiben auf der Fahrbahn.
func test_every_line_fits_every_bus() -> void:
	const HALF_TRACK: float = 1.15
	var world: WorldData = load(WorldData.PATH)
	var index: WorldIndex = WorldIndex.create(world)
	for route: LineRoute in LineNetwork.shared().routes:
		var bed: RoadBed = RoadBed.around(index, route.path)
		for which: BusSpec.Id in _LAYOUTS:
			var spec: BusSpec = BusSpec.create(which)
			var track: SweptPath = SweptPath.new(spec, _flat(route.path[0]), route.heading_at(0.0))
			var astray: String = ""
			for at: int in range(1, floori(route.stops[-1].distance)):
				track.advance(_flat(route.point_at(at)))
				# Aufgestellt wird der Bus gestreckt, das kann am Anfang neben der Straße sein.
				if at < spec.length or not astray.is_empty():
					continue
				for spot: SweptPath.Spot in track.spots:
					var side: Vector2 = spot.right() * HALF_TRACK
					if spot.is_axle and not (bed.has(spot.place() - side) and bed.has(spot.place() + side)):
						astray = "%.0f m hinter der Vorderachse bei %d m %s" % [spot.behind, at, spot.place().round()]
			check(astray.is_empty(), "%s, %s: Rad neben der Fahrbahn, %s" % [route.title(), spec.display_name, astray])


## Umkreis dreier aufeinanderfolgender Punkte.
static func _radius(a: Vector2, b: Vector2, c: Vector2) -> float:
	var doubled: float = absf((b - a).cross(c - a))
	return a.distance_to(b) * b.distance_to(c) * c.distance_to(a) / maxf(doubled * 2.0, 0.0001)


static func _flat(place: Vector3) -> Vector2:
	return Vector2(place.x, place.z)
