extends TestCase
## Prüft Bauzeiten, Verteilung der Öffnungen und die vorgefertigten Fassadenteile.

const _STEP: int = 7

static var _world: WorldData
static var _index: WorldIndex
static var _houses: Array[BuildingModel] = []


## Jedes siebte Wohnhaus der Spielwelt, fertig geplant.
func _models() -> Array[BuildingModel]:
	if _world == null:
		_world = load(WorldData.PATH)
		_index = WorldIndex.create(_world)
		for number: int in range(0, _world.buildings.size(), _STEP):
			if _world.buildings[number].kind == WorldTypes.BuildingKind.HOUSE:
				_houses.append(BuildingModel.create(_world.buildings[number], _world, _index))
	return _houses


func _share(era: BuildingStyle.Era, from: float, to: float) -> float:
	var found: int = 0
	var total: int = 0
	for model: BuildingModel in _models():
		var centrality: float = _index.centrality(model.building.footprint[0])
		if centrality < from or centrality > to:
			continue
		total += 1
		found += 1 if model.style.era == era else 0
	check(total > 20, "Genug Häuser zwischen %.1f und %.1f: %d" % [from, to, total])
	return found / maxf(total, 1.0)


func test_old_houses_surround_the_church() -> void:
	var center: float = _share(BuildingStyle.Era.OLD, 0.7, 1.0)
	var edge: float = _share(BuildingStyle.Era.OLD, 0.0, 0.1)
	check(center > 0.35, "Alte Häuser im Ortskern: %.2f" % center)
	check(edge < 0.12, "Alte Häuser am Ortsrand: %.2f" % edge)
	var modern: float = _share(BuildingStyle.Era.MODERN, 0.7, 1.0)
	check(modern < 0.08, "Neubauten im Ortskern: %.2f" % modern)
	check(_share(BuildingStyle.Era.MODERN, 0.0, 0.1) > 0.12, "Neubauten am Ortsrand")


func test_street_fronts_are_not_blank() -> void:
	var blank: PackedVector2Array = []
	var total: int = 0
	for model: BuildingModel in _models():
		for wall: BuildingModel.Wall in model.walls:
			if not wall.is_front or wall.length < 6.0:
				continue
			total += 1
			var windows: Array[BuildingModel.WallPanel] = model.panels.filter(
				func(panel: BuildingModel.WallPanel) -> bool:
					return panel.wall == wall and panel.kind == BuildingModel.Opening.WINDOW
			)
			if windows.is_empty() and not model.is_blocked(wall, wall.length * 0.25, 1.0):
				blank.append(wall.from)
	check(total > 250, "Genug Straßenseiten: %d" % total)
	check(blank.size() * 100 <= total, "Fensterlose Fronten: %s" % blank)


## Öffnungen liegen innerhalb ihrer Wand und überschneiden sich nicht.
func test_openings_fit_their_walls() -> void:
	var broken: PackedStringArray = []
	for model: BuildingModel in _models():
		for first: int in model.panels.size():
			var panel: BuildingModel.WallPanel = model.panels[first]
			if panel.wall == null:
				continue
			var start: float = _along(panel)
			if start < 0.0 or start + panel.size.x > panel.wall.length:
				broken.append("Überstand bei %s" % panel.origin)
			for second: int in range(first + 1, model.panels.size()):
				var other: BuildingModel.WallPanel = model.panels[second]
				if other.wall == panel.wall and _rect(panel).intersects(_rect(other)):
					broken.append("Überschneidung bei %s" % panel.origin)
	check(broken.is_empty(), "%d Fehler: %s" % [broken.size(), broken.slice(0, 5)])


## Klappläden brauchen neben jedem Fenster Platz bis zum nächsten.
func test_clearance_is_free_wall() -> void:
	var broken: PackedVector3Array = []
	for model: BuildingModel in _models():
		for panel: BuildingModel.WallPanel in model.panels:
			if panel.wall == null or panel.clearance <= 0.0 or panel.balcony:
				continue
			var space: Rect2 = _rect(panel).grow_individual(
				panel.clearance - 0.01, -0.05, panel.clearance - 0.01, -0.05
			)
			for other: BuildingModel.WallPanel in model.panels:
				if other != panel and other.wall == panel.wall and space.intersects(_rect(other)):
					broken.append(panel.origin)
	check(broken.is_empty(), "Kein Platz für Läden: %s" % broken.slice(0, 5))


static func _along(panel: BuildingModel.WallPanel) -> float:
	return (Vector2(panel.origin.x, panel.origin.z) - panel.wall.from).dot(panel.wall.direction)


static func _rect(panel: BuildingModel.WallPanel) -> Rect2:
	return Rect2(Vector2(_along(panel), panel.origin.y), panel.size)


func test_kit_is_complete() -> void:
	var kit: BuildingKit = BuildingKit.new(WorldMaterials.new())
	check_equal(kit.meshes.size(), BuildingKit.Part.size(), "Ein Mesh je Bauteil")
	for part: int in kit.meshes.size():
		var label: String = BuildingKit.Part.find_key(part)
		var bounds: AABB = kit.meshes[part].get_aabb()
		check(kit.meshes[part].get_surface_count() > 0, "%s ist leer" % label)
		check(bounds.get_longest_axis_size() > 0.05, "%s ist zu klein" % label)
		check(bounds.get_longest_axis_size() < 3.5, "%s ist zu groß" % label)


## Die Kacheldetails bestehen aus wenigen Exemplarlisten und gültiger Geometrie.
func test_details_are_sound() -> void:
	_models()
	var tile: Vector2i = Vector2i(-10, 2)
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	var origin: Vector3 = Vector3(corner.x, 0.0, corner.y)
	var mesher: BuildingDetailMesher = BuildingDetailMesher.new(origin, _index)
	for building: BuildingData in WorldIndex.items(_index.buildings, tile):
		mesher.add(BuildingModel.create(building, _world, _index))
	var broken: int = 0
	for part: SurfaceBuilder in [
		mesher.canvas.solid, mesher.canvas.paint, mesher.canvas.glass
	] as Array[SurfaceBuilder]:
		for vertex: Vector3 in part.vertices:
			broken += 0 if vertex.is_finite() and Vector2(vertex.x, vertex.z).length() < 600.0 else 1
	check_equal(broken, 0, "Ungültige Eckpunkte")
	var solid: SurfaceBuilder = mesher.canvas.solid
	check_equal(solid.custom.size(), solid.vertices.size() * 4, "Baustoffangaben vollständig")
	var parts: int = 0
	for buffer: PackedFloat32Array in mesher.canvas.parts.buffers.values():
		check_equal(buffer.size() % PartBatches.STRIDE, 0, "Ganze Exemplare")
		parts += floori(buffer.size() / float(PartBatches.STRIDE))
	check(parts > 300, "Bauteile in der Kachel: %d" % parts)


func test_part_batches_keep_place_and_color() -> void:
	var batches: PartBatches = PartBatches.new()
	var at: Transform3D = Transform3D(
		Basis(Vector3.UP, 0.7).scaled(Vector3(1.0, 2.0, 0.5)), Vector3(3.0, 4.0, 5.0)
	)
	batches.place(1, Transform3D.IDENTITY, Color.WHITE)
	batches.place(1, at, Color(0.25, 0.5, 0.75))
	batches.place(0, at, Color.BLACK)
	var meshes: Array[ArrayMesh] = [ArrayMesh.new(), ArrayMesh.new()]
	var all: Array[MultiMesh] = batches.to_multimeshes(meshes)
	check_equal(all.size(), 2, "Eine Liste je Teil")
	check_equal(all[0].instance_count, 2, "Zwei Exemplare")
	# Ohne Grafikkarte gibt MultiMesh seinen Speicher nicht zurück, also zählt der Eingang.
	var stored: PackedFloat32Array = batches.buffers[1].slice(PartBatches.STRIDE)
	var expected: PackedFloat32Array = []
	for row: int in 3:
		expected.append_array([at.basis.x[row], at.basis.y[row], at.basis.z[row], at.origin[row]])
	expected.append_array([0.25, 0.5, 0.75, 1.0])
	check_equal(stored, expected, "Lage und Farbe zeilenweise abgelegt")
	var some: Array[MultiMesh] = batches.to_multimeshes(
		meshes, func(part: int) -> bool: return part == 0
	)
	check_equal(some.size(), 1, "Aussortierte Teile entfallen")


## Fachwerkbalken bleiben auf ihrer Wand oder ihrem Giebel.
func test_timber_frame_stays_on_the_facade() -> void:
	_models()
	var found: int = 0
	var broken: int = 0
	for building: BuildingData in _world.buildings:
		if building.kind != WorldTypes.BuildingKind.HOUSE or found >= 12:
			continue
		if not BuildingStyle.create(building, _index.centrality(building.footprint[0])).has_timber_frame:
			continue
		found += 1
		var model: BuildingModel = BuildingModel.create(building, _world, _index)
		var canvas: PartCanvas = PartCanvas.new(Vector3.ZERO)
		TimberFrame.add(canvas, model)
		check(not canvas.solid.is_empty(), "Kein Balken an %s" % building.footprint[0])
		var top: float = model.floor_height + model.style.eaves + model.plan.wings[0].rise
		for vertex: Vector3 in canvas.solid.vertices:
			var inside: bool = building.bounds.grow(0.3).has_point(Vector2(vertex.x, vertex.z))
			broken += 0 if inside and vertex.y < top and vertex.y > model.floor_height - 0.3 else 1
	check(found >= 8, "Fachwerkhäuser: %d" % found)
	check_equal(broken, 0, "Balkenenden neben der Fassade")
