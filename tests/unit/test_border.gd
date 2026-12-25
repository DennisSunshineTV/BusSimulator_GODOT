extends TestCase
## Prüft den Rand des Spielgebiets: Sperren auf allen Straßen, Wände dahinter und die Hinweise.

const _LINE_GAP: float = 20.0

static var _world: WorldData = load(WorldData.PATH)
static var _index: WorldIndex = WorldIndex.create(_world)


static func _closures() -> Array[WorldPoint]:
	return _world.points.filter(
		func(point: WorldPoint) -> bool: return point.kind == WorldTypes.PointKind.CLOSURE
	)


## Wer nur auf Straßen fährt, steht vor jedem Ende der Welt an einer Schranke.
func test_no_road_leaves_the_world_open() -> void:
	var closed: Dictionary[RoadSegment, bool] = {}
	for closure: WorldPoint in _closures():
		var spot: RoadSpot = _index.road_spot(BorderWatch.place_of(closure), 1.0)
		check(spot != null, "Sperre bei %s steht auf keiner Straße" % closure.position)
		if spot != null:
			closed[spot.geometry.segment] = true
			check(absf(spot.offset) < 0.2, "Sperre bei %s sitzt auf der Achse" % closure.position)
	check(closed.size() >= 30, "%d Sperren" % closed.size())
	var links: Dictionary[int, Array] = {}
	var places: Dictionary[int, Vector2] = {}
	for road: RoadSegment in _world.roads:
		if not road.is_drivable():
			continue
		places[road.start_node] = Vector2(road.points[0].x, road.points[0].z)
		places[road.end_node] = Vector2(road.points[-1].x, road.points[-1].z)
		if not closed.has(road):
			for pair: Vector2i in [
				Vector2i(road.start_node, road.end_node), Vector2i(road.end_node, road.start_node)
			] as Array[Vector2i]:
				if not links.has(pair.x):
					links[pair.x] = []
				links[pair.x].append(pair.y)
	var open: Array[int] = []
	var seen: Dictionary[int, bool] = {}
	for node: int in places:
		if places[node].distance_to(Vector2(-2480.0, 510.0)) < 200.0:
			open.append(node)
			seen[node] = true
	while not open.is_empty():
		var node: int = open.pop_back()
		check(_world.bounds().has_point(places[node]), "Offenes Straßenende bei %s" % places[node])
		for next: int in links.get(node, []):
			if not seen.has(next):
				seen[next] = true
				open.append(next)
	check(seen.size() > 500, "%d Kreuzungen erreicht" % seen.size())


func test_lines_never_meet_a_closure() -> void:
	for closure: WorldPoint in _closures():
		var place: Vector2 = BorderWatch.place_of(closure)
		for route: LineRoute in LineNetwork.shared().routes:
			var nearest: float = INF
			for point: Vector3 in route.path:
				nearest = minf(nearest, place.distance_to(Vector2(point.x, point.z)))
			check(nearest > _LINE_GAP, "Linie %s führt %.0f m an der Sperre bei %s vorbei" % [
				route.title(), nearest, place
			])


## Die Schranke reicht über die ganze Fahrbahn und zeigt dem ankommenden Verkehr das Schild.
func test_closure_spans_the_road() -> void:
	for closure: WorldPoint in _closures():
		var spot: RoadSpot = _index.road_spot(BorderWatch.place_of(closure), 1.0)
		var site: PropLayer.Site = PropLayer.Site.new(closure.position)
		ClosureMesher.new(site, spot, closure.facing).build()
		var across: Vector3 = Vector3(-closure.facing.y, 0.0, closure.facing.x)
		var least: float = INF
		var most: float = -INF
		var highest: float = 0.0
		for vertex: Vector3 in site.paint.vertices:
			least = minf(least, vertex.dot(across))
			most = maxf(most, vertex.dot(across))
			highest = maxf(highest, vertex.y)
		var label: String = "Sperre bei %s" % closure.position.round()
		check(least < -spot.half() and most > spot.half(), "%s: %.1f bis %.1f m" % [label, least, most])
		check(most - least < spot.half() * 2.0 + 2.5, "%s ist %.1f m breit" % [label, most - least])
		check(highest > 2.0, "%s: Schild in %.1f m Höhe" % [label, highest])
		check(site.obstacle_faces().size() > 100, "%s hält Fahrzeuge auf" % label)
		check_equal(site.signs.labels.is_empty(), false, "%s trägt eine Aufschrift" % label)
		check(
			site.signs.labels[0].transform.basis.z.dot(Vector3(closure.facing.x, 0.0, closure.facing.y)) > 0.9,
			"%s zeigt zum Verkehr" % label
		)


func test_walls_surround_the_world() -> void:
	var border: WorldBorder = WorldBorder.create(_world.bounds())
	var bounds: Rect2 = _world.bounds()
	var boxes: Array[Rect2] = []
	for node: Node in border.get_children():
		var shape: BoxShape3D = (node as CollisionShape3D).shape
		var middle: Vector3 = (node as CollisionShape3D).position
		boxes.append(Rect2(
			middle.x - shape.size.x * 0.5, middle.z - shape.size.z * 0.5, shape.size.x, shape.size.z
		))
	for step: int in 400:
		var share: float = step / 100.0
		var along: float = fmod(share, 1.0)
		var edge: Vector2 = [
			Vector2(lerpf(bounds.position.x, bounds.end.x, along), bounds.position.y - 1.0),
			Vector2(lerpf(bounds.position.x, bounds.end.x, along), bounds.end.y + 1.0),
			Vector2(bounds.position.x - 1.0, lerpf(bounds.position.y, bounds.end.y, along)),
			Vector2(bounds.end.x + 1.0, lerpf(bounds.position.y, bounds.end.y, along))
		][floori(share)]
		check(boxes.any(func(box: Rect2) -> bool: return box.has_point(edge)), "Lücke bei %s" % edge)
	for box: Rect2 in boxes:
		check(not box.intersects(bounds.grow(-0.01)), "Wand %s ragt ins Spielgebiet" % box)
	check_near(border.distance_to(bounds.position + Vector2(7.0, 300.0)), 7.0, 0.001, "Abstand zur Wand")
	border.free()


func test_driver_is_told_once() -> void:
	var border: WorldBorder = WorldBorder.create(_world.bounds())
	var watch: BorderWatch = BorderWatch.create(_world, border)
	var told: PackedStringArray = []
	watch.notice.connect(func(text: String) -> void: told.append(text))
	var closure: WorldPoint = _closures().filter(func(point: WorldPoint) -> bool:
		return _index.road_spot(BorderWatch.place_of(point), 1.0).geometry.segment.ref == "L 98"
	)[0]
	var place: Vector2 = BorderWatch.place_of(closure)
	for away: float in [200.0, 60.0, 40.0, 20.0] as Array[float]:
		watch.update(1.0, place + closure.facing * away, closure.facing)
	check_equal(told.size(), 0, "Kein Hinweis beim Wegfahren")
	for away: float in [200.0, 60.0, 40.0, 20.0] as Array[float]:
		watch.update(1.0, place + closure.facing * away, -closure.facing)
	check_equal(told.size(), 1, "Ein Hinweis beim Heranfahren")
	watch.update(1.0, place + closure.facing * 300.0, closure.facing)
	var edge: Vector2 = Vector2(_world.bounds().position.x + 5.0, -600.0)
	watch.update(1.0, edge, Vector2.LEFT)
	check_equal(told.size(), 2, "Hinweis am Rand abseits der Straßen")
	check(watch.closure_before(place - closure.facing * 40.0) == closure, "Ort hinter der Sperre")
	check(watch.closure_before(place + closure.facing * 40.0) == null, "Ort vor der Sperre")
	border.free()
