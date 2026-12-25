extends TestCase
## Prüft Verschlüsselung, Jahreslauf und Aufteilung der Felder.

static var _world: WorldData = load(WorldData.PATH)


func test_codes_survive_round_trip() -> void:
	for step: int in 180:
		var angle: float = deg_to_rad(step)
		var along: Vector2 = FieldCode.along(FieldCode.direction_byte(angle))
		check(along.dot(Vector2.from_angle(angle)) > 0.9999, "Richtung bei %d Grad" % step)
	for crop: int in range(1, CropCalendar.Crop.size()):
		for variant: int in FieldCode.VARIANTS:
			var code: int = FieldCode.crop_byte(crop, variant)
			check(code > 0 and code < CropTable.ROWS, "Fruchtbyte %d" % code)
			check_equal(FieldCode.crop_of(code), crop, "Frucht aus %d" % code)
			check_equal(FieldCode.variant_of(code), variant, "Variante aus %d" % code)


func test_frame_is_right_handed_rotation() -> void:
	var direction: int = FieldCode.direction_byte(deg_to_rad(30.0))
	var axis: Vector2 = FieldCode.along(direction)
	var frame: Vector2 = FieldCode.to_frame(axis * 12.0 - axis.orthogonal() * 5.0, direction)
	check(frame.is_equal_approx(Vector2(12.0, 5.0)), "Feldkoordinaten %s" % frame)


func test_crops_follow_the_seasons() -> void:
	var bloom: CropCalendar.Stage = _on(CropCalendar.Crop.RAPESEED, Season.Id.SPRING)
	check_equal(bloom.plant, HerbPlan.Kind.RAPESEED, "Raps blüht im Frühling")
	check(bloom.color.r > 0.6 and bloom.color.b < 0.2, "Rapsblüte ist gelb: %s" % bloom.color)
	for crop: CropCalendar.Crop in [
		CropCalendar.Crop.WHEAT, CropCalendar.Crop.BARLEY
	] as Array[CropCalendar.Crop]:
		check(_on(crop, Season.Id.SUMMER).height > 0.7, "%s steht im Sommer" % CropCalendar.NAMES[crop])
		check(_on(crop, Season.Id.WINTER).height < 0.15, "%s ist im Winter niedrig" % CropCalendar.NAMES[crop])
	check(_on(CropCalendar.Crop.MAIZE, Season.Id.WINTER).cover == 0.0, "Im Winter liegt der Maisacker brach")
	check(
		_harvest_day(CropCalendar.Crop.BARLEY) < _harvest_day(CropCalendar.Crop.WHEAT)
		and _harvest_day(CropCalendar.Crop.WHEAT) < _harvest_day(CropCalendar.Crop.MAIZE),
		"Reihenfolge der Ernte: Gerste, Weizen, Mais"
	)


func _on(crop: CropCalendar.Crop, season: Season.Id) -> CropCalendar.Stage:
	return CropCalendar.stage(crop, Season.DAYS[season])


## Erster Tag mit Stoppeln.
func _harvest_day(crop: CropCalendar.Crop) -> int:
	for day: int in Season.DAYS_PER_YEAR:
		if CropCalendar.stage(crop, day).soil == WorldTypes.Ground.FIELD_STUBBLE:
			return day
	return Season.DAYS_PER_YEAR


func test_growth_is_steady_and_plausible() -> void:
	for crop: int in range(1, CropCalendar.Crop.size()):
		var label: String = CropCalendar.NAMES[crop]
		var last: float = CropCalendar.stage(crop as CropCalendar.Crop, 0).height
		var fastest: float = 0.0
		for day: int in range(1, Season.DAYS_PER_YEAR + 1):
			var stage: CropCalendar.Stage = CropCalendar.stage(crop as CropCalendar.Crop, day)
			fastest = maxf(fastest, stage.height - last)
			last = stage.height
			if stage.height < 0.0 or stage.height > 2.6 or stage.cover < 0.0 or stage.cover > 1.0:
				check(false, "%s am Tag %d: Höhe %.2f, Deckung %.2f" % [label, day, stage.height, stage.cover])
				break
			if stage.row <= 0.0:
				check(false, "%s ohne Reihenabstand" % label)
				break
		check(fastest < 0.06, "%s wächst höchstens 6 cm am Tag, nicht %.2f m" % [label, fastest])


func test_table_describes_every_crop() -> void:
	var table: CropTable = CropTable.new()
	check_equal(
		Vector2i(table.texture.get_size()), Vector2i(CropTable.COLUMNS, CropTable.ROWS), "Größe der Tabelle"
	)
	var image: Image = CropTable._draw(Season.DAYS[Season.Id.SUMMER])
	for column: int in CropTable.COLUMNS:
		check_equal(image.get_pixel(column, 0), Color(0, 0, 0, 0), "Zeile ohne Frucht bleibt leer")
	var wheat: int = FieldCode.crop_byte(CropCalendar.Crop.WHEAT, 1)
	check(image.get_pixel(0, wheat).a > 0.9, "Weizen bedeckt den Boden")
	check_near(image.get_pixel(1, wheat).r, 0.86, 0.1, "Weizenhöhe")


func test_farmland_is_fully_sown() -> void:
	var fields: int = 0
	var bare: int = 0
	var seen: Dictionary[int, int] = {}
	for cell: int in range(0, _world.ground.size(), 7):
		if _world.ground[cell] != WorldTypes.Ground.FIELD_CROP:
			continue
		fields += 1
		var crop: int = FieldCode.crop_of(_world.fields[cell * 2 + 1])
		if crop == CropCalendar.Crop.NONE:
			bare += 1
		else:
			seen[crop] = seen.get(crop, 0) + 1
	check(fields > 50000, "Ackerland: %d Rasterpunkte geprüft" % fields)
	check(bare < fields * 0.03, "%d von %d Ackerpunkten ohne Frucht" % [bare, fields])
	check_equal(seen.size(), CropCalendar.Crop.size() - 1, "Alle Früchte kommen vor")
	for crop: int in seen:
		check(
			seen[crop] > fields * 0.02,
			"%s auf %.1f %% der Fläche" % [CropCalendar.NAMES[crop], seen[crop] * 100.0 / fields]
		)


## Ein Schlag ist mehrere Bänder breit; einzelne verstreute Punkte wären ein Fehler der Planung.
func test_parcels_are_contiguous() -> void:
	var width: int = _world.grid_size.x
	var borders: int = 0
	var fields: int = 0
	for cell: int in range(width, _world.ground.size() - width, 5):
		var crop: int = _world.fields[cell * 2 + 1]
		if crop == 0 or _world.ground[cell] != WorldTypes.Ground.FIELD_CROP:
			continue
		fields += 1
		var same: int = 0
		for near: int in [cell - 1, cell + 1, cell - width, cell + width] as Array[int]:
			same += 1 if _world.fields[near * 2 + 1] == crop else 0
		borders += 1 if same < 2 else 0
	check(borders < fields * 0.01, "%d von %d Punkten stehen allein" % [borders, fields])


## Der Shader rechnet jedes Quadrat dem Schlag seiner Mitte zu. Bei gleicher Richtung beiderseits
## eines Wegs wüchse die Frucht der anderen Seite in einem Streifen mit.
func test_roads_part_the_crops() -> void:
	const OUTSIDE: float = 7.0
	const HALF_TURN: int = 128
	var pairs: int = 0
	var alike: int = 0
	for number: int in range(0, _world.roads.size(), 2):
		var segment: RoadSegment = _world.roads[number]
		if segment.bridge or segment.tunnel:
			continue
		var road: RoadGeometry = RoadGeometry.create(segment)
		var gap: float = segment.widest() * 0.5 + OUTSIDE
		for station: float in [0.3, 0.7] as Array[float]:
			var left: int = _field_at(road.sample(road.length() * station, -gap))
			var right: int = _field_at(road.sample(road.length() * station, gap))
			if left < 0 or right < 0:
				continue
			pairs += 1
			alike += 1 if left % HALF_TURN == right % HALF_TURN else 0
	check(pairs > 200, "Wege zwischen Feldern: %d Stellen geprüft" % pairs)
	# Wo ein Weg blind im Feld endet, ist es derselbe Schlag.
	check(alike < pairs * 0.15, "An %d von %d Stellen laufen beide Felder gleich" % [alike, pairs])


## Richtung der Reihen an einer Stelle, -1 abseits der Äcker.
func _field_at(place: Vector3) -> int:
	var cell: Vector2i = Vector2i(
		((Vector2(place.x, place.z) - _world.grid_origin) / _world.grid_step).round()
	)
	if not Rect2i(Vector2i.ZERO, _world.grid_size).has_point(cell):
		return -1
	var at: int = cell.y * _world.grid_size.x + cell.x
	if _world.ground[at] != WorldTypes.Ground.FIELD_CROP or _world.fields[at * 2 + 1] == 0:
		return -1
	return _world.fields[at * 2]


## In der Ferne hebt der Shader das Gelände auf Bestandshöhe. Neben Straßen wäre das ein Wall
## vor der Fahrbahn. Zum Feldrand hin steigt es über mehrere Rasterpunkte an, sonst zackt er.
func test_raised_terrain_keeps_clear_of_roads() -> void:
	var index: WorldIndex = WorldIndex.create(_world)
	var tile: Vector2i = WorldStreamer.tile_of(Vector2(-300, -190))
	for stride: int in [1, 4] as Array[int]:
		var layer: TerrainLayer = TerrainLayer.new(_world, null, stride, 256.0)
		var raised: int = 0
		var partly: int = 0
		var closest: float = INF
		for x: int in range(-2, 3):
			for y: int in range(-2, 3):
				var near: Vector2i = tile + Vector2i(x, y)
				var surface: SurfaceBuilder = layer.build_surface(near)
				for vertex: int in surface.vertices.size():
					if surface.colors[vertex].b <= 0.0:
						continue
					raised += 1
					partly += 1 if surface.colors[vertex].b < 0.99 else 0
					closest = minf(closest, _road_gap(index, near, surface.uvs[vertex]))
		check(raised > 100, "Stufe %d: %d angehobene Punkte" % [stride, raised])
		check(partly > raised * 0.05, "Stufe %d: %d Punkte steigen erst an" % [stride, partly])
		check(closest > stride * 2.0, "Stufe %d: angehobenes Gelände %.1f m neben der Fahrbahn" % [stride, closest])


## Abstand zum nächsten Fahrbahnrand der Kachel.
func _road_gap(index: WorldIndex, tile: Vector2i, place: Vector2) -> float:
	var gap: float = INF
	for part: Vector3i in WorldIndex.items(index.roads, tile):
		var geometry: RoadGeometry = index.geometries[part.x]
		if not geometry.segment.is_drivable() or geometry.segment.bridge:
			continue
		for step: int in range(part.y, part.z):
			var a: Vector2 = Vector2(geometry.points[step].x, geometry.points[step].z)
			var b: Vector2 = Vector2(geometry.points[step + 1].x, geometry.points[step + 1].z)
			var near: Vector2 = Geometry2D.get_closest_point_to_segment(place, a, b)
			gap = minf(gap, near.distance_to(place) - geometry.halves[step])
	return gap
