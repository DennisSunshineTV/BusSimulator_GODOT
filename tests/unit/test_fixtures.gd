extends TestCase
## Prüft Gegenstände im öffentlichen Raum, Friedhöfe, Spielfelder und Läden.

static var _world: WorldData = load(WorldData.PATH)
static var _index: WorldIndex = WorldIndex.create(_world)


func test_every_kind_has_a_sound_model() -> void:
	for kind: int in Fixture.Kind.size():
		var title: String = Fixture.Kind.keys()[kind]
		for look: int in FixtureKit.LOOKS:
			var canvas: PlotCanvas = FixtureKit.build(kind as Fixture.Kind, look)
			var corners: int = 0
			var broken: int = 0
			for surface: SurfaceBuilder in [canvas.solid, canvas.paint, canvas.wire] as Array[SurfaceBuilder]:
				corners += surface.vertices.size()
				for normal: Vector3 in surface.normals:
					broken += 0 if absf(normal.length() - 1.0) < 0.01 else 1
				for color: Color in surface.colors:
					broken += 0 if minf(color.r, minf(color.g, color.b)) >= 0.0 else 1
			check(corners > 40, "%s hat %d Ecken" % [title, corners])
			check_equal(broken, 0, "%s: ungültige Normalen oder Farben" % title)


func test_domes_face_outwards() -> void:
	var mesher: ThingMesher = ThingMesher.new()
	mesher.dome(Vector3.ZERO, Vector3.ONE, Color.WHITE)
	var faces: PackedVector3Array = mesher.canvas.paint.faces()
	var inward: int = 0
	for at: int in range(0, faces.size(), 3):
		var normal: Vector3 = (faces[at + 2] - faces[at]).cross(faces[at + 1] - faces[at])
		inward += 1 if normal.dot(faces[at] + faces[at + 1] + faces[at + 2]) < 0.0 else 0
	check_equal(inward, 0, "Nach innen gewandte Flächen")


func test_fixtures_keep_clear() -> void:
	check(_world.fixtures.size() > 1500, "%d Gegenstände" % _world.fixtures.size())
	check_equal(_world.fixtures.size(), _world.fixture_kinds.size(), "Orte und Arten")
	var on_roads: int = 0
	var in_houses: int = 0
	for number: int in _world.fixtures.size():
		var place: Vector2 = Vector2(_world.fixtures[number].x, _world.fixtures[number].y)
		var spot: RoadSpot = _index.road_spot(place, 9.0)
		# Hinter dem Ende einer Sackgasse ist der Versatz nur eine Projektion.
		if spot != null and spot.distance > 0.01 and spot.distance < spot.geometry.length() - 0.01:
			on_roads += 1 if absf(spot.offset) < spot.half() else 0
		if _world.fixture_kinds[number] == Fixture.Kind.PUMP:
			continue
		for building: BuildingData in WorldIndex.items(_index.buildings, WorldStreamer.tile_of(place)):
			if building.bounds.has_point(place) and Polygons.contains(building.footprint, place):
				in_houses += 1
	check_equal(on_roads, 0, "Gegenstände auf Fahrbahnen")
	check_equal(in_houses, 0, "Gegenstände in Gebäuden")


func test_graves_do_not_overlap() -> void:
	const LEAST: float = 1.2
	var graves: PackedVector2Array = []
	for number: int in _world.fixtures.size():
		if _world.fixture_kinds[number] >= Fixture.Kind.GRAVE:
			graves.append(Vector2(_world.fixtures[number].x, _world.fixtures[number].y))
	check(graves.size() > 1000, "%d Gräber" % graves.size())
	graves.sort()
	var crowded: int = 0
	for index: int in graves.size():
		var next: int = index + 1
		while next < graves.size() and graves[next].x - graves[index].x < LEAST:
			crowded += 1 if graves[index].distance_to(graves[next]) < LEAST else 0
			next += 1
	check_equal(crowded, 0, "Ineinander stehende Gräber")


func test_courts_are_equipped_and_level() -> void:
	check(_world.courts.size() >= 12, "%d Spielfelder" % _world.courts.size())
	for court: CourtData in _world.courts:
		var place: String = "Feld bei %.0f/%.0f" % [court.center.x, court.center.y]
		check(court.size.x > court.size.y, "%s ist länger als breit" % place)
		var half: Vector2 = court.size * 0.5
		var lowest: float = INF
		var highest: float = -INF
		for corner: Vector2 in [
			Vector2(-half.x, -half.y), Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)
		] as Array[Vector2]:
			var at: Vector2 = court.center + court.along * corner.x + court.along.orthogonal() * corner.y
			lowest = minf(lowest, _world.height_at(at))
			highest = maxf(highest, _world.height_at(at))
		check(highest - lowest < court.size.length() * 0.045, "%s fällt %.1f m" % [place, highest - lowest])
		var gear: int = 0
		for fixture: Vector3 in _world.fixtures:
			if Vector2(fixture.x, fixture.y).distance_to(court.center) < half.x + 1.0:
				gear += 1
		check(gear >= (2 if court.kind == CourtData.Kind.SOCCER else 1), "%s hat Tor oder Netz" % place)


func test_shops_show_goods_and_a_sign() -> void:
	var shops: int = 0
	var signs: int = 0
	var trades: int = 0
	for building: BuildingData in _world.buildings:
		if building.trade.is_empty():
			continue
		trades += 1
		var model: BuildingModel = BuildingModel.create(building, _world, _index)
		var canvas: PartCanvas = PartCanvas.new(Vector3.ZERO)
		var label: LabelSpec = TradeSign.add(canvas, model)
		if label != null:
			signs += 1
			check_equal(label.text, building.sign_text(), "Schrift auf dem Schild")
			check(label.transform.origin.y > model.floor_height + 2.3, "%s hängt über den Türen" % building.trade)
		if not building.has_shop:
			continue
		shops += 1
		var windows: int = 0
		for panel: BuildingModel.WallPanel in model.panels:
			windows += 1 if panel.kind == BuildingModel.Opening.SHOP and panel.traits == 1 else 0
		check(windows > 0, "%s bei %s ohne Schaufenster" % [building.trade, building.footprint[0].round()])
	check(shops > 15, "%d Läden" % shops)
	check(signs > trades * 0.8, "%d von %d Betrieben mit Schild" % [signs, trades])


func test_mapped_hedges_are_trimmed_in_town() -> void:
	var trimmed: int = 0
	var wild: int = 0
	for line: LinearFeature in _world.linear_features:
		if line.kind == WorldTypes.LineKind.HEDGE:
			if _index.is_trimmed(line):
				trimmed += 1
			else:
				wild += 1
	check(trimmed > 10, "%d geschnittene und %d freie Hecken" % [trimmed, wild])
