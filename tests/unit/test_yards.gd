extends TestCase
## Prüft Zuschnitt, Höhe und Ausstattung der Höfe und Parkplätze.

static var _world: WorldData = load(WorldData.PATH)
static var _index: WorldIndex = WorldIndex.create(_world)


func test_outlines_are_consistent() -> void:
	check(_world.yards.size() > 500, "%d Höfe" % _world.yards.size())
	var broken: int = 0
	for yard: YardData in _world.yards:
		var is_sound: bool = (
			yard.outline.size() >= 3 and yard.edges.size() == yard.outline.size()
			and Polygons.is_clockwise(yard.outline)
			and yard.goods.size() == yard.goods_kinds.size()
			and not Polygons.triangulate(yard.outline).is_empty()
		)
		broken += 0 if is_sound else 1
	check_equal(broken, 0, "Fehlerhafte Umrisse")


func test_roads_and_houses_stay_clear() -> void:
	var on_road: int = 0
	for geometry: RoadGeometry in _index.geometries:
		if geometry.segment.bridge or geometry.segment.tunnel:
			continue
		# Sackgassen enden genau auf dem Hofrand, deshalb ohne die Endpunkte.
		for step: int in range(1, geometry.points.size() - 1, 2):
			for side: float in [-0.45, 0.0, 0.45] as Array[float]:
				var place: Vector3 = geometry.points[step] + geometry.sides[step] * geometry.segment.width * side
				on_road += 1 if _index.yard_at(Vector2(place.x, place.z)) != null else 0
	# An engen Biegungen darf eine Ecke den Fahrbahnrand streifen.
	check(on_road <= 2, "%d Fahrbahnpunkte unter Höfen" % on_road)
	var on_homes: int = 0
	for building: BuildingData in _world.buildings:
		if building.kind == WorldTypes.BuildingKind.HOUSE:
			for corner: Vector2 in building.footprint:
				on_homes += 1 if _index.yard_at(corner) != null else 0
	check_equal(on_homes, 0, "Höfe unter Wohnhäusern")


func test_every_hall_has_a_yard() -> void:
	var halls: int = 0
	var without: int = 0
	for building: BuildingData in _world.buildings:
		if (
			building.kind != WorldTypes.BuildingKind.INDUSTRIAL
			or Polygons.area(building.footprint) < 100.0
		):
			continue
		halls += 1
		var has_yard: bool = false
		for ring: PackedVector2Array in Geometry2D.offset_polygon(building.footprint, 2.0):
			for corner: Vector2 in ring:
				has_yard = has_yard or _index.yard_at(corner) != null
		without += 0 if has_yard else 1
	check(halls > 200, "%d Hallen" % halls)
	check(without < halls * 0.02, "%d von %d Hallen ohne Hof" % [without, halls])


func test_bays_lie_inside_and_apart() -> void:
	var total: int = 0
	var outside: int = 0
	var doubled: int = 0
	for yard: YardData in _world.yards:
		for number: int in yard.rows.size():
			var row: BayRow = yard.rows[number]
			total += row.count
			for bay: int in row.count:
				var center: Vector2 = row.center_of(bay)
				# Fahrgassen teilen einen Platz in mehrere Höfe; eine Reihe darf darüber hinweggehen.
				outside += 0 if yard.contains(center) or _index.yard_at(center) != null else 1
				for other: int in number:
					doubled += 1 if Geometry2D.is_point_in_polygon(center, yard.rows[other].outline()) else 0
	check(total > 2500, "%d Stellplätze" % total)
	check(outside < total * 0.005, "%d von %d Stellplätzen liegen auf keinem Hof" % [outside, total])
	check_equal(doubled, 0, "Doppelt belegte Stellplätze")


## Autos dürfen weder in der Luft stehen noch im Boden stecken, und der Bus muss ohne Stufe
## auf den Hof fahren können.
func test_decks_meet_roads_and_cover_the_ground() -> void:
	var step: float = 0.0
	var joints: int = 0
	var sunk: int = 0
	var points: int = 0
	for center: Vector2 in [Vector2(-2050, 110), Vector2(-1500, 360), Vector2(4500, 540)] as Array[Vector2]:
		var tile: Vector2i = WorldStreamer.tile_of(center)
		var area: Rect2 = WorldStreamer.tile_rect(tile)
		var level: GroundLevel = _index.ground_level(tile)
		for yard: YardData in WorldIndex.items(_index.yards, tile):
			for edge: int in yard.edges.size():
				var middle: Vector2 = (yard.outline[edge] + yard.outline[(edge + 1) % yard.edges.size()]) * 0.5
				if not area.has_point(middle):
					continue
				points += 1
				sunk += 1 if level.deck_height_at(middle) < _world.surface_height_at(middle) else 0
				var beyond: Vector2 = middle + yard.outward(edge) * 0.15
				var road: float = maxf(level.road_height_at(beyond), level.height_at(beyond))
				if yard.edges[edge] == YardData.Edge.ROAD and is_finite(level.road_height_at(beyond)):
					joints += 1
					step = maxf(step, absf(level.deck_height_at(middle) - road))
	check(points > 100, "%d Randpunkte geprüft" % points)
	check(joints > 30, "%d Kanten an Fahrbahnen geprüft" % joints)
	check_equal(sunk, 0, "Decke unter dem Gelände")
	check(step < 0.04, "Stufe zwischen Hof und Straße: %.3f m" % step)


func test_yards_are_drivable() -> void:
	const SPAN: float = 4.0
	var steep: int = 0
	var points: int = 0
	for yard: YardData in _world.yards:
		for corner: int in range(0, yard.outline.size(), 4):
			var place: Vector2 = yard.outline[corner].lerp(yard.bounds.get_center(), 0.3)
			var ahead: Vector2 = place + Vector2.from_angle(corner) * SPAN
			if not yard.contains(place) or not yard.contains(ahead):
				continue
			points += 1
			steep += 1 if absf(_world.surface_height_at(place) - _world.surface_height_at(ahead)) > SPAN * 0.14 else 0
	check(points > 800, "%d Stellen geprüft" % points)
	check(steep < points * 0.02, "%d von %d Stellen steiler als 14 %%" % [steep, points])


func test_goods_and_fences_keep_off_the_road() -> void:
	var goods: int = 0
	var blocked: int = 0
	for yard: YardData in _world.yards:
		for item: Vector3 in yard.goods:
			goods += 1
			blocked += 0 if yard.contains(Vector2(item.x, item.y)) else 1
	check(goods > 800, "%d Teile Lagergut" % goods)
	check_equal(blocked, 0, "Lagergut neben dem Hof")
	var fenced: int = 0
	var length: float = 0.0
	for yard: YardData in _world.yards:
		for line: PackedVector2Array in yard.fences:
			for index: int in range(1, line.size()):
				length += line[index - 1].distance_to(line[index])
				var spot: RoadSpot = _index.road_spot((line[index - 1] + line[index]) * 0.5, 5.0)
				if spot == null or spot.distance < 1.0 or spot.distance > spot.geometry.length() - 1.0:
					continue
				fenced += 1 if absf(spot.offset) < spot.geometry.segment.width * 0.5 else 0
	check(length > 10000.0, "%.0f m Zaun" % length)
	check_equal(fenced, 0, "Zäune auf der Fahrbahn")


func test_every_kind_of_goods_has_a_mesh() -> void:
	for kind: int in YardData.Goods.size():
		for look: int in YardKit.LOOKS:
			var canvas: PlotCanvas = GoodsMesher.build(kind as YardData.Goods, look)
			var corners: int = canvas.solid.vertices.size() + canvas.paint.vertices.size()
			var top: float = 0.0
			for corner: Vector3 in canvas.solid.vertices + canvas.paint.vertices:
				top = maxf(top, corner.y)
			check(corners > 40 and corners < 12000, "Lagergut %d.%d: %d Eckpunkte" % [kind, look, corners])
			check(top > 0.7 and top < 5.0, "Lagergut %d.%d ist %.1f m hoch" % [kind, look, top])
