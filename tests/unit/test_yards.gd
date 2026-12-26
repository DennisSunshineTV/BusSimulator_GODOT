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


## Eine Ecke darf nicht verschwinden, nur weil der Umriss dort beginnt und fast doppelt endet.
func test_tidying_keeps_every_corner() -> void:
	var square: PackedVector2Array = [
		Vector2(0.0, 0.0), Vector2(10.0, 0.0), Vector2(10.0, 10.0), Vector2(0.0, 10.0)
	]
	for first: int in square.size():
		var outline: PackedVector2Array = []
		for step: int in square.size():
			outline.append(square[(first + step) % square.size()])
		for twin: Vector2 in [Vector2.ZERO, Vector2(0.03, 0.0), Vector2(0.0, 0.03)] as Array[Vector2]:
			var doubled: PackedVector2Array = outline.duplicate()
			doubled.append(outline[0] + twin)
			var tidy: PackedVector2Array = OutlineCutter.tidied(doubled)
			check_equal(tidy.size(), 4, "Vier Ecken ab %s" % outline[0])
			check_near(Polygons.area(tidy), 100.0, 0.4, "Volle Fläche ab %s" % outline[0])
	# Punkte auf einer geraden Kante entfallen, auch wenn der Umriss mitten darauf beginnt.
	square.insert(0, Vector2(0.0, 5.0))
	square.insert(2, Vector2(5.0, 0.0))
	check_equal(OutlineCutter.tidied(square).size(), 4, "Nur die Ecken bleiben")


## Schmale Ausläufer entfallen, spitze Ecken bleiben ganz: Sonst läge an jeder schräg angeschnittenen
## Hofkante ein Grasdreieck mit einem Stück Bordstein.
func test_sharp_corners_survive_the_cutting() -> void:
	var wedge: PackedVector2Array = OutlineCutter.positive([
		Vector2(0.0, 0.0), Vector2(20.0, 0.0), Vector2(20.0, 20.0)
	])
	var opened: Array[PackedVector2Array] = OutlineCutter.opened(wedge, 0.35)
	check_equal(opened.size(), 1, "Ein Stück")
	check_near(Polygons.area(OutlineCutter.tidied(opened[0])), 200.0, 0.1, "Keine Ecke fehlt")
	check_equal(OutlineCutter.tidied(opened[0]).size(), 3, "Weiterhin ein Dreieck")
	# Auch wenn kurz vor der Ecke noch ein Punkt auf der Kante liegt.
	wedge.insert(1, wedge[0].lerp(wedge[1], 0.01))
	wedge.insert(2, wedge[2].lerp(wedge[1], 0.01))
	opened = OutlineCutter.opened(wedge, 0.35)
	check_near(
		Polygons.area(OutlineCutter.tidied(opened[0])), 200.0, 0.1, "Keine Ecke fehlt trotz Zwischenpunkten"
	)
	# Runde Ränder behalten ihre Punkte, spitz ist dort nichts.
	var round_yard: PackedVector2Array = []
	for step: int in 72:
		round_yard.append(Vector2.from_angle(TAU * step / 72.0) * 6.0)
	opened = OutlineCutter.opened(OutlineCutter.positive(round_yard), 0.35)
	check(opened[0].size() <= 72, "Kein Punkt zu viel im Bogen: %d" % opened[0].size())
	# Ein 40 cm breiter Streifen ragt aus dem Hof.
	var strip: PackedVector2Array = OutlineCutter.positive([
		Vector2(0.0, 0.0), Vector2(20.0, 0.0), Vector2(20.0, 9.0), Vector2(30.0, 9.0), Vector2(30.0, 9.4),
		Vector2(20.0, 9.4), Vector2(20.0, 20.0), Vector2(0.0, 20.0)
	])
	opened = OutlineCutter.opened(strip, 0.35)
	check_equal(opened.size(), 1, "Der Hof bleibt ein Stück")
	check_near(Polygons.area(opened[0]), 400.0, 0.1, "Der Streifen entfällt")


## Zwischen zwei Anschlüssen bleibt keine kurze freie Kante mit Bordstein übrig.
func test_yards_have_no_notches() -> void:
	const SHORTEST: float = 0.6
	const WIDEST: float = 1.1
	var notches: PackedStringArray = []
	for yard: YardData in _world.yards:
		var count: int = yard.outline.size()
		for edge: int in count:
			var before: int = (edge + count - 1) % count
			var after: int = (edge + 1) % count
			if (
				yard.edges[edge] != YardData.Edge.FREE or yard.edges[before] == YardData.Edge.FREE
				or yard.edges[after] == YardData.Edge.FREE
			):
				continue
			var a: Vector2 = yard.outline[edge]
			var b: Vector2 = yard.outline[after]
			var hit: Variant = Geometry2D.line_intersects_line(
				yard.outline[before], a - yard.outline[before], b, yard.outline[(after + 1) % count] - b
			)
			if hit == null or a.distance_to(b) > SHORTEST:
				continue
			var corner: Vector2 = hit
			if corner.distance_to(a) < WIDEST and corner.distance_to(b) < WIDEST:
				notches.append(str(corner.round()))
	check(notches.size() < _world.yards.size() * 0.004, "%d Kerben: %s" % [notches.size(), ", ".join(notches.slice(0, 5))])


func test_roads_and_houses_stay_clear() -> void:
	var on_road: int = 0
	for geometry: RoadGeometry in _index.geometries:
		if geometry.segment.bridge or geometry.segment.tunnel:
			continue
		# Sackgassen enden genau auf dem Hofrand, deshalb ohne die Endpunkte.
		for step: int in range(1, geometry.points.size() - 1, 2):
			for side: float in [-0.9, 0.0, 0.9] as Array[float]:
				var place: Vector3 = geometry.points[step] + geometry.sides[step] * geometry.halves[step] * side
				on_road += 1 if _index.yard_at(Vector2(place.x, place.z)) != null else 0
	# An engen Biegungen darf eine Ecke den Fahrbahnrand streifen.
	check(on_road <= 12, "%d Fahrbahnpunkte unter Höfen" % on_road)
	var on_homes: int = 0
	for building: BuildingData in _world.buildings:
		# Läden dürfen in einem Wirtschaftshof stehen; [InteriorCuts] schneidet ihn im Raum aus.
		if building.kind == WorldTypes.BuildingKind.HOUSE and building.trade.is_empty():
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
					doubled += 1 if Polygons.contains(yard.rows[other].outline(), center) else 0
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
				fenced += 1 if absf(spot.offset) < spot.half() else 0
	check(length > 10000.0, "%.0f m Zaun" % length)
	check_equal(fenced, 0, "Zäune auf der Fahrbahn")


func test_yards_leave_shop_doors_free() -> void:
	check_equal(EntranceClearer.clear(_world), Vector2i.ZERO, "Lagergut und Zäune vor Ladentüren")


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
