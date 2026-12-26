extends TestCase
## Prüft die importierte Spielwelt auf Vollständigkeit und Plausibilität.

static var _world: WorldData = load(WorldData.PATH)


func test_villages_and_connection_exist() -> void:
	check_equal(_world.format_version, WorldData.FORMAT_VERSION, "Formatversion")
	check(_world.buildings.size() > 30000, "%d Gebäude" % _world.buildings.size())
	check(_world.attribution.contains("OpenStreetMap"), "Nennung OpenStreetMap")
	check(_world.attribution.contains("Copernicus"), "Nennung Copernicus")
	var names: Dictionary[String, bool] = {}
	for road: RoadSegment in _world.roads:
		names[road.name] = true
		names[road.ref] = true
	for expected: String in [
		"Koblenzer Straße", "Plaidter Straße", "Hauptstraße", "L 98", "L 117", "Industriestraße", "Poststraße", "B 9"
	] as Array[String]:
		check(names.has(expected), "Straße %s" % expected)


func test_bus_can_drive_between_villages() -> void:
	var links: Dictionary[int, PackedInt32Array] = {}
	for road: RoadSegment in _world.roads:
		if road.is_drivable() and road.road_class > WorldTypes.RoadClass.LINK:
			for pair: Vector2i in [
				Vector2i(road.start_node, road.end_node), Vector2i(road.end_node, road.start_node)
			] as Array[Vector2i]:
				var list: PackedInt32Array = links.get(pair.x, PackedInt32Array())
				list.append(pair.y)
				links[pair.x] = list
	var reached: Dictionary[int, bool] = {}
	var open: Array[int] = [_node_near(Vector2(-2480, 510))]
	while not open.is_empty():
		var node: int = open.pop_back()
		if reached.has(node):
			continue
		reached[node] = true
		open.append_array(Array(links.get(node, PackedInt32Array()) as PackedInt32Array))
	check(reached.has(_node_near(Vector2(2550, -676))), "Ochtendung – Bassenheim verbunden")
	check(reached.has(_node_near(Vector2(5158, -3660))), "Ochtendung – Mülheim-Kärlich verbunden")
	check(reached.has(_node_near(Vector2(7500, -4600))), "Ochtendung – Industriestraße verbunden")


func _node_near(target: Vector2) -> int:
	var best: float = INF
	var result: int = -1
	for road: RoadSegment in _world.roads:
		if road.road_class in [WorldTypes.RoadClass.MAIN, WorldTypes.RoadClass.MINOR]:
			var distance: float = Vector2(road.points[0].x, road.points[0].z).distance_to(target)
			if distance < best:
				best = distance
				result = road.start_node
	return result


func test_heights_match_reality() -> void:
	# Bekannte Höhen aus den OSM-Gipfelangaben. Das Raster glättet Kuppen etwas ab.
	check_near(_world.height_at(Vector2(-185, 980)), 372.0, 15.0, "Karmelenberg")
	check_near(_world.height_at(Vector2(2003, 1854)), 321.0, 12.0, "Kuppe bei 321 m")
	check_near(_world.height_at(Vector2(-3482, -2133)), 164.0, 20.0, "Schmale Felskuppe bei 164 m")


func test_road_gradients_are_drivable() -> void:
	# Zwischen dicht aufeinanderfolgenden Kreuzungen bleiben kurze steile Rampen; es zählt die
	# Steigung auf der Länge eines Radstands.
	const SPAN: float = 6.0
	const STEEPEST: float = 0.155
	var steepest: float = 0.0
	var where: Vector3 = Vector3.ZERO
	var label: String = ""
	for road: RoadSegment in _world.roads:
		if road.road_class > WorldTypes.RoadClass.MINOR:
			continue
		for index: int in range(1, road.points.size()):
			var first: int = index - 1
			var step: Vector3 = road.points[index] - road.points[first]
			var length: float = Vector2(step.x, step.z).length()
			while length < SPAN and first > 0:
				first -= 1
				step = road.points[index] - road.points[first]
				length = Vector2(step.x, step.z).length()
			if length > 1.0 and absf(step.y) / length > steepest:
				steepest = absf(step.y) / length
				where = road.points[index]
				label = "%s %s%s" % [road.ref, road.name, " Brücke" if road.bridge else ""]
	check(steepest < STEEPEST, "Größte Steigung %.1f %% bei %s, %s" % [steepest * 100.0, where, label])


func test_curves_have_no_kinks() -> void:
	var sharp: int = 0
	var checked: int = 0
	for road: RoadSegment in _world.roads:
		if not road.is_drivable():
			continue
		var path: RoadGeometry = RoadGeometry.create(road)
		for index: int in range(2, path.points.size()):
			var before: Vector3 = path.points[index - 1] - path.points[index - 2]
			var after: Vector3 = path.points[index] - path.points[index - 1]
			var turn: float = Vector2(before.x, before.z).angle_to(Vector2(after.x, after.z))
			checked += 1
			sharp += 1 if absf(turn) > deg_to_rad(10.0) else 0
	check(sharp < checked * 0.0008, "%d von %d Punkten knicken sichtbar" % [sharp, checked])


func test_terrain_stays_below_roads() -> void:
	var worst: float = -INF
	var where: Vector3 = Vector3.ZERO
	var checked: int = 0
	var above: int = 0
	for road: RoadSegment in _world.roads:
		if not road.is_drivable():
			continue
		# Auch Brücken und die Fahrbahnränder: Dort lag schon Gelände auf der Straße.
		var geometry: RoadGeometry = RoadGeometry.create(road)
		var half: float = road.width * 0.5
		for step: int in int(geometry.length() / 2.0) + 1:
			for side: float in [-half, 0.0, half] as Array[float]:
				var point: Vector3 = geometry.sample(step * 2.0, side)
				var excess: float = _world.height_at(Vector2(point.x, point.z)) - point.y
				# Straßen reichen ein paar Meter über den Rand der Welt.
				if not _world.bounds().has_point(Vector2(point.x, point.z)):
					continue
				checked += 1
				above += 1 if excess > 0.0 else 0
				if excess > worst:
					worst = excess
					where = point
	check(above == 0, "%d von %d Punkten verschüttet, max. %.2f m bei %s" % [
		above, checked, worst, where
	])


func test_terrain_stays_below_paths() -> void:
	var checked: int = 0
	var above: int = 0
	for road: RoadSegment in _world.roads:
		if road.is_drivable() or road.bridge:
			continue
		var geometry: RoadGeometry = RoadGeometry.create(road)
		for step: int in int(geometry.length() / 3.0):
			for side: float in [-0.5, 0.0, 0.5] as Array[float]:
				var point: Vector3 = geometry.sample(step * 3.0, side * road.width)
				checked += 1
				if _world.height_at(Vector2(point.x, point.z)) > point.y:
					above += 1
	# Unmittelbar neben Straßendämmen darf die Böschung einzelne Stellen berühren.
	check(above < checked * 0.001, "%d von %d Wegpunkten verschüttet" % [above, checked])


## Die Fahrbahn einer Brücke darf zwischen den Widerlagern nicht durchhängen.
func test_bridges_are_straight() -> void:
	var worst: float = 0.0
	var where: Vector3 = Vector3.ZERO
	for road: RoadSegment in _world.roads:
		if not road.bridge or not road.is_drivable():
			continue
		var total: float = road.length()
		var travelled: float = 0.0
		for index: int in range(1, road.points.size()):
			travelled += road.points[index - 1].distance_to(road.points[index])
			var straight: float = lerpf(road.points[0].y, road.points[-1].y, travelled / total)
			# Eine lange Talbrücke folgt dem Gefälle der Straße.
			var sag: float = straight - road.points[index].y - maxf(total * 0.003, 0.5)
			if sag > worst:
				worst = sag
				where = road.points[index]
	check(worst < 1.0, "Durchhang %.2f m über dem Erlaubten bei %s" % [worst, where])


func test_bridges_have_clearance() -> void:
	var tight: PackedStringArray = []
	for upper: RoadSegment in _world.roads:
		if not upper.bridge:
			continue
		for lower: RoadSegment in _world.roads:
			if lower.bridge or lower.road_class > WorldTypes.RoadClass.LOCAL:
				continue
			# Die eigene Anschlussstraße berührt die Brücke am Ende.
			if (
				lower.start_node in [upper.start_node, upper.end_node]
				or lower.end_node in [upper.start_node, upper.end_node]
			):
				continue
			if absf(lower.points[0].x - upper.points[0].x) > 1500.0:
				continue
			var gap: float = _gap(upper.points, lower.points)
			if gap < 5.0:
				tight.append("%.1f m bei %s (%s)" % [gap, upper.points[0], lower.ref])
	check(tight.is_empty(), "Zu niedrig: %s" % ", ".join(tight))


func _gap(upper: PackedVector3Array, lower: PackedVector3Array) -> float:
	for i: int in range(1, upper.size()):
		for j: int in range(1, lower.size()):
			var a: Vector2 = Vector2(upper[i - 1].x, upper[i - 1].z)
			var b: Vector2 = Vector2(lower[j - 1].x, lower[j - 1].z)
			var hit: Variant = Geometry2D.segment_intersects_segment(
				a, Vector2(upper[i].x, upper[i].z), b, Vector2(lower[j].x, lower[j].z)
			)
			if hit != null:
				return upper[i].y - lower[j].y
	return INF


func test_bus_stops_and_routes() -> void:
	var names: Dictionary[String, bool] = {}
	for stop: BusStop in _world.bus_stops:
		names[stop.name] = true
		check(stop.facing.length() > 0.9, "Ausrichtung %s" % stop.name)
	for expected: String in ["Raiffeisenplatz", "Plaidter Straße", "Kirche", "Im Sässel"]:
		check(names.has(expected), "Haltestelle %s" % expected)
	var lines: Dictionary[String, int] = {}
	for route: BusRoute in _world.bus_routes:
		var known: int = lines.get(route.line, 0)
		lines[route.line] = maxi(known, route.stops.size())
	var stops_of_350: int = lines.get("350", 0)
	check(stops_of_350 >= 5, "Linie 350 mit mehreren Halten: %s" % lines)


func test_junction_outlines_are_valid() -> void:
	var broken: int = 0
	for junction: RoadJunction in _world.junctions:
		var flat: PackedVector2Array = []
		for point: Vector3 in junction.outline:
			flat.append(Vector2(point.x, point.z))
		if Polygons.triangulate(flat).is_empty():
			broken += 1
	check(broken * 50 < _world.junctions.size(), "%d von %d fehlerhaft" % [
		broken, _world.junctions.size()
	])
