extends TestCase
## Prüft Dachzerlegung und Gebäudegeometrie an Musterformen und echten Grundrissen.

const _RECTANGLE: Array[Vector2] = [
	Vector2(0, 8), Vector2(12, 8), Vector2(12, 0), Vector2(0, 0)
]
const _L_SHAPE: Array[Vector2] = [
	Vector2(0, 14), Vector2(6, 14), Vector2(6, 8), Vector2(16, 8), Vector2(16, 0), Vector2(0, 0)
]

static var _world: WorldData
static var _index: WorldIndex


func _load_world() -> void:
	if _world == null:
		_world = load(WorldData.PATH)
		_index = WorldIndex.create(_world)


static func _plan(points: Array[Vector2], shape: WorldTypes.RoofShape) -> RoofPlan:
	return RoofPlan.create(PackedVector2Array(points), shape, 0.8, 6.0, 0.5, 0.3)


## Dachhöhe an einem Punkt; -1, wenn das Dach ihn nicht überdeckt.
static func _roof_height(plan: RoofPlan, place: Vector2) -> float:
	var highest: float = -1.0
	for piece: RoofPiece in plan.pieces:
		if Geometry2D.is_point_in_polygon(place, piece.polygon):
			highest = maxf(highest, piece.height_at(place))
	for area: PackedVector2Array in plan.flat_areas:
		if Geometry2D.is_point_in_polygon(place, area):
			highest = maxf(highest, 0.0)
	return highest


func test_gabled_rectangle() -> void:
	var plan: RoofPlan = _plan(_RECTANGLE, WorldTypes.RoofShape.GABLED)
	check_equal(plan.wings.size(), 1, "Ein Flügel")
	check_equal(plan.pieces.size(), 2, "Zwei Dachflächen")
	check_equal(plan.gables.size(), 2, "Zwei Giebel")
	check_near(_roof_height(plan, Vector2(6, 3.99)), 3.2, 0.02, "Firsthöhe")
	check_near(_roof_height(plan, Vector2(6, 0.01)), 0.0, 0.02, "Traufhöhe")


func test_l_shape_gets_two_wings() -> void:
	var plan: RoofPlan = _plan(_L_SHAPE, WorldTypes.RoofShape.GABLED)
	check_equal(plan.wings.size(), 2, "Haupt- und Seitenflügel")
	check(plan.wings[1].rise < plan.wings[0].rise, "Seitenfirst liegt tiefer")
	check(
		absf(plan.wings[0].axis.dot(plan.wings[1].axis)) < 0.01, "Seitenflügel steht quer"
	)
	for place: Vector2 in [Vector2(3, 13), Vector2(3, 3), Vector2(15, 4)] as Array[Vector2]:
		check(_roof_height(plan, place) > 0.0, "Dach über %s" % place)
	check(_roof_height(plan, Vector2(12, 12)) < 0.0, "Kein Dach über dem Innenwinkel")


## Kirchenschiff mit Strebepfeilern und vieleckiger Apsis.
func test_church_plan_drops_buttresses_and_finds_the_apse() -> void:
	var points: Array[Vector2] = [Vector2(0, 0)]
	for bay: int in 4:
		for step: Vector2 in [
			Vector2(3.5, 0), Vector2(3.5, -0.9), Vector2(4.4, -0.9), Vector2(4.4, 0)
		] as Array[Vector2]:
			points.append(step + Vector2(bay * 5.0, 0))
	points.append_array([
		Vector2(22, 0), Vector2(22, 2), Vector2(25, 3.5), Vector2(26, 6), Vector2(25, 8.5),
		Vector2(22, 10), Vector2(22, 12), Vector2(0, 12)
	] as Array[Vector2])
	points.reverse()
	var outline: RoofOutline = RoofOutline.of(PackedVector2Array(points))
	check_equal(outline.stubs.size(), 4, "Strebepfeiler")
	check_equal(outline.apse.size(), 5, "Ecken der Apsis")
	check_equal(outline.ring.size(), 9, "Ecken der Wände")
	var plan: RoofPlan = _plan(points, WorldTypes.RoofShape.GABLED)
	check_near(_roof_height(plan, Vector2(11, 6)), 4.8, 0.05, "First über der Schiffsmitte")
	check_near(_roof_height(plan, Vector2(11, 0.02)), 0.0, 0.05, "Gerade Traufe trotz Pfeilern")
	check(_roof_height(plan, Vector2(24.5, 6)) > 0.3, "Dach über der Apsis")


func test_shallow_steps_keep_the_eave_straight() -> void:
	var outline: RoofOutline = RoofOutline.new()
	outline.ring = [
		Vector2(0, 8), Vector2(12, 8), Vector2(12, 0.4), Vector2(6, 0.4), Vector2(6, 0), Vector2(0, 0)
	]
	var cover: PackedVector2Array = outline.cover()
	check_equal(cover.size(), 4, "Ecken")
	check_near(RoofOutline.extent(cover, Vector2.RIGHT).size.y, 8.0, 0.01, "Tiefe")
	check_near(Polygons.area(cover), 96.0, 0.1, "Fläche ohne Rücksprung")


func test_round_tank_gets_a_cone() -> void:
	var points: Array[Vector2] = []
	for step: int in 16:
		points.append(Vector2.from_angle(-step * TAU / 16.0) * 6.0)
	var plan: RoofPlan = _plan(points, WorldTypes.RoofShape.GABLED)
	check_equal(plan.pieces.size(), 16, "Dachflächen")
	check(_roof_height(plan, Vector2.ZERO) > 1.0, "Spitze in der Mitte")
	for step: int in 40:
		var place: Vector2 = Vector2.from_angle(step * 0.41) * 5.7
		if _roof_height(plan, place) < 0.0:
			check(false, "Lücke bei %s" % place)
			return


func test_real_roofs_cover_their_buildings() -> void:
	_load_world()
	var uncovered: int = 0
	var samples: int = 0
	for number: int in range(0, _world.buildings.size(), 9):
		var building: BuildingData = _world.buildings[number]
		var style: BuildingStyle = BuildingStyle.create(building)
		var plan: RoofPlan = RoofPlan.create(
			building.footprint, style.shape, style.slope, style.max_rise, 0.4, 0.3
		)
		for x: int in 5:
			for y: int in 5:
				var place: Vector2 = building.bounds.position + building.bounds.size * Vector2(
					(x + 0.5) / 5.0, (y + 0.5) / 5.0
				)
				if Geometry2D.is_point_in_polygon(place, plan.ring):
					samples += 1
					uncovered += 1 if _roof_height(plan, place) < -0.01 else 0
	check(samples > 5000, "Genug Stichproben (%d)" % samples)
	check(uncovered <= samples * 0.002, "Unbedeckte Stellen: %d von %d" % [uncovered, samples])


func test_real_building_meshes_are_sound() -> void:
	_load_world()
	var mesher: BuildingMesher = BuildingMesher.new(Vector3.ZERO)
	var doors: int = 0
	var dwellings: int = 0
	for number: int in range(0, _world.buildings.size(), 23):
		var model: BuildingModel = BuildingModel.create(_world.buildings[number], _world, _index)
		mesher.add(model)
		if model.building.kind == WorldTypes.BuildingKind.HOUSE:
			dwellings += 1
			doors += 1 if model.panels.any(
				func(panel: BuildingModel.WallPanel) -> bool:
					return panel.kind == BuildingModel.Opening.DOOR
			) else 0
	var broken: int = 0
	for part: SurfaceBuilder in [mesher.solids, mesher.openings] as Array[SurfaceBuilder]:
		check_equal(part.custom.size(), part.vertices.size() * 4, "Zusatzdaten vollständig")
		for vertex: Vector3 in part.vertices:
			broken += 0 if vertex.is_finite() and absf(vertex.y) < 1000.0 else 1
	check_equal(broken, 0, "Ungültige Eckpunkte")
	check(doors >= dwellings * 0.85, "Haustüren: %d von %d Häusern" % [doors, dwellings])
