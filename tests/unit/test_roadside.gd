extends TestCase
## Bordsteine, Gehwege, Warteplätze und Schachtdeckel.

static var _world: WorldData
static var _index: WorldIndex


func _load_world() -> void:
	if _world == null:
		_world = load(WorldData.PATH)
		_index = WorldIndex.create(_world)


## Kacheln rund um den Ortskern von Ochtendung.
func _town_tiles() -> Array[Vector2i]:
	var center: Vector2i = WorldStreamer.tile_of(Vector2(-2450.0, 540.0))
	var tiles: Array[Vector2i] = []
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			tiles.append(center + Vector2i(x, y))
	return tiles


func test_corner_curves_never_turn_back() -> void:
	_load_world()
	var bad: PackedVector3Array = []
	for junction: RoadJunction in _world.junctions:
		for corner: PackedVector3Array in junction.corners:
			for index: int in range(2, corner.size()):
				var before: Vector3 = corner[index - 1] - corner[index - 2]
				var after: Vector3 = corner[index] - corner[index - 1]
				if before.length() < 0.001 or after.length() < 0.001 or before.dot(after) < 0.0:
					bad.append(corner[index - 1])
	check(bad.is_empty(), "Kehren in Bordsteinkurven: %s" % bad.slice(0, 5))


## Bordstein und Gehweg einer Kreuzung gehen ohne Fuge in die der Straße über.
func test_kerbs_join_at_every_mouth() -> void:
	const SEAM: float = 0.03
	_load_world()
	var open: PackedStringArray = []
	var ends: int = 0
	for junction: RoadJunction in _world.junctions:
		var arms: JunctionArms = _index.arms_of(junction)
		for corner: PackedVector3Array in junction.corners:
			for edge: Vector3 in [corner[0], corner[-1]] as Array[Vector3]:
				var gap: float = INF
				for arm: JunctionArms.Arm in arms.arms:
					var side: Vector3 = arm.geometry.sides[-1 if arm.at_end else 0] * arm.half()
					gap = minf(gap, (arm.place() + side).distance_to(edge))
					gap = minf(gap, (arm.place() - side).distance_to(edge))
				ends += 1
				if gap > SEAM:
					open.append("%s %.2f m" % [edge.round(), gap])
	check(ends > 6000, "%d Enden geprüft" % ends)
	check(open.size() <= 2, "%d Fugen: %s" % [open.size(), ", ".join(open.slice(0, 5))])


func test_corner_directions_keep_the_width() -> void:
	# Viertelkreis im Uhrzeigersinn: Außen liegt auf der Seite des Mittelpunkts.
	var corner: PackedVector3Array = []
	for step: int in 10:
		var angle: float = step / 9.0 * PI * 0.5
		corner.append(Vector3(sin(angle), 0.0, cos(angle)) * 5.0)
	var outward: PackedVector3Array = RoadEdge.corner_directions(corner)
	for index: int in corner.size():
		check(outward[index].length() >= 0.999 and outward[index].length() < 1.05, "Länge an Punkt %d" % index)
		check(outward[index].dot(corner[index]) > 0.0, "Richtung an Punkt %d" % index)


func test_walk_height_keeps_outer_edge_at_lowered_kerbs() -> void:
	const WALK: float = 1.6
	check_near(RoadsideMesher.walk_height(WALK, 1.0, 0.0), 0.12, 0.001, "Normaler Bord")
	var low: float = RoadsideMesher.walk_height(WALK, KerbPlan.LOWERED, 0.0)
	check(low > 0.02 and low < 0.035, "Abgesenkter Bord ist rund 3 cm hoch")
	check_near(
		RoadsideMesher.walk_height(WALK, KerbPlan.LOWERED, WALK), RoadsideMesher.walk_height(WALK, 1.0, WALK),
		0.001, "Äußerer Rand bleibt"
	)
	check_near(RoadsideMesher.walk_height(WALK, KerbPlan.RAISED, 0.0), 0.18, 0.001, "Haltestellenbord")


func test_kerbs_are_lowered_at_driveways() -> void:
	_load_world()
	var entries: int = 0
	var lowered: int = 0
	for tile: Vector2i in _town_tiles():
		var kerbs: KerbPlan = _index.kerb_plan(tile)
		for plot: Plot in _index.plots.of(tile):
			for patch: Plot.Patch in plot.patches:
				var gate: Vector2 = patch.corners[0].lerp(patch.corners[1], 0.5)
				if not patch.is_entry or patch.corners[0].distance_to(patch.corners[1]) < 2.4:
					continue
				var spot: RoadSpot = _index.road_spot(gate, 9.0)
				if spot == null or spot.distance < 4.0 or spot.distance > spot.geometry.length() - 4.0:
					continue
				entries += 1
				if kerbs.height_at(spot.number, spot.offset > 0.0, spot.distance) < 0.5:
					lowered += 1
	check(entries > 50, "Einfahrten gefunden: %d" % entries)
	check(lowered > entries * 0.9, "Abgesenkt: %d von %d" % [lowered, entries])


func test_kerb_heights_have_no_steps() -> void:
	const STEP: float = 0.1
	_load_world()
	for tile: Vector2i in _town_tiles():
		var kerbs: KerbPlan = _index.kerb_plan(tile)
		for part: Vector3i in WorldIndex.items(_index.roads, tile):
			var length: float = _index.geometries[part.x].length()
			for is_right: bool in [false, true] as Array[bool]:
				var last: float = kerbs.height_at(part.x, is_right, 0.0)
				check_near(last, 1.0, 0.01, "Bord am Straßenende")
				for step: int in range(1, floori(length / STEP)):
					var height: float = kerbs.height_at(part.x, is_right, step * STEP)
					if absf(height - last) > 0.2:
						check(false, "Sprung im Bord von Straße %d bei %.1f m" % [part.x, step * STEP])
						return
					last = height


func test_every_stop_has_a_platform() -> void:
	_load_world()
	# In den alten Ortskernen stehen die Häuser stellenweise auf ganzer Länge am Fahrbahnrand.
	const MOST_CRAMPED: int = 2
	var count: int = 0
	var cramped: PackedStringArray = []
	for platforms: Array in _index.platforms.values():
		for platform: StopPlatform in platforms:
			count += 1
			if platform.width < 1.2:
				cramped.append(platform.stop.name)
				continue
			var title: String = "%s (Straße %d)" % [platform.stop.name, platform.number]
			check(platform.door >= platform.from and platform.door <= platform.to, "%s: Tür am Bord" % title)
			var usable: float = platform.geometry.length() - KerbPlan.SLOPE * 2.0
			check(
				platform.to - platform.from >= minf(usable, 8.0) - 0.1,
				"%s ist %.1f m lang" % [title, platform.to - platform.from]
			)
			var kerbs: KerbPlan = _index.kerb_plan(WorldStreamer.tile_of(
				Vector2(platform.stop.position.x, platform.stop.position.z)
			))
			check_near(
				kerbs.height_at(platform.number, platform.side > 0.0, platform.door), KerbPlan.RAISED, 0.01,
				"%s: erhöhter Bord an der Tür" % title
			)
			var mast: Vector3 = platform.place_at(0.0, platform.mast_offset())
			check_near(
				_index.standing_height(Vector2(mast.x, mast.z)), mast.y, 0.04, "%s: Mast steht auf" % title
			)
			for area: PackedVector2Array in platform.areas(0.0):
				for corner: Vector2 in area:
					check(not _index.is_inside_building(corner), "%s liegt frei" % title)
	check_equal(count, _world.bus_stops.size(), "Warteplätze")
	check(cramped.size() <= MOST_CRAMPED, "Zu schmal: %s" % ", ".join(cramped))


func test_ironwork_lies_on_the_street() -> void:
	_load_world()
	var kinds: Dictionary[Ironwork.Kind, int] = {}
	for tile: Vector2i in _town_tiles():
		var first: Array[Ironwork.Item] = Ironwork.plan(_index, tile).items
		check_equal(first.size(), Ironwork.plan(_index, tile).items.size(), "Wiederholbar")
		for item: Ironwork.Item in first:
			kinds[item.kind] = kinds.get(item.kind, 0) + 1
			var spot: RoadSpot = _index.road_spot(Vector2(item.place.x, item.place.z), 9.0)
			check(spot != null, "Deckel an einer Straße")
			var beyond: float = absf(spot.offset) - spot.half()
			var walk: float = spot.geometry.segment.sidewalk_right if spot.offset > 0.0 else spot.geometry.segment.sidewalk_left
			check(beyond < walk, "%s liegt %.1f m neben der Straße" % [Ironwork.Kind.keys()[item.kind], beyond - walk])
			check(item.side.cross(item.ahead).y > 0.9, "Deckel liegt flach")
	check_equal(kinds.size(), Ironwork.Kind.size(), "Alle Arten kommen vor")


func test_road_surfaces_face_up() -> void:
	_load_world()
	for tile: Vector2i in _town_tiles():
		var surfaces: RoadSurfaces = _index.road_surfaces(tile)
		var layers: Array[SurfaceBuilder] = surfaces.roads.values()
		for walk: RoadSurfaces.Part in RoadSurfaces.WALKS:
			layers.append(surfaces.parts[walk])
		for layer: SurfaceBuilder in layers:
			var faces: PackedVector3Array = layer.faces()
			var area: float = 0.0
			var twisted: float = 0.0
			for index: int in range(0, faces.size(), 3):
				# Vorderseiten laufen im Uhrzeigersinn. In engen Kehren überlappt der innere Rand.
				var normal: Vector3 = (faces[index + 2] - faces[index]).cross(faces[index + 1] - faces[index])
				area += absf(normal.y)
				twisted += maxf(-normal.y, 0.0)
			check(twisted <= area * 0.005, "Kachel %s: %.2f m² verdreht" % [tile, twisted * 0.5])


func test_terrain_has_no_pits() -> void:
	_load_world()
	const DEEPEST: float = 1.5
	const AROUND: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		# Ein Bach, der schräg durchs Raster läuft, ist keine Grube.
		Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)
	]
	var size: Vector2i = _world.grid_size
	var pits: PackedVector2Array = []
	for row: int in range(1, size.y - 1):
		for column: int in range(1, size.x - 1):
			var here: float = _world.height_at_cell(column, row) + DEEPEST
			var is_pit: bool = true
			for step: Vector2i in AROUND:
				if _world.height_at_cell(column + step.x, row + step.y) <= here:
					is_pit = false
					break
			if is_pit:
				var place: Vector2 = _world.grid_origin + Vector2(column, row) * _world.grid_step
				if not (_is_under_bridge(place) or _is_pond_bed(place)):
					pits.append(place)
	check(pits.is_empty(), "Gruben im Gelände: %s" % pits.slice(0, 5))


## Unterführungen liegen zu Recht tief.
func _is_under_bridge(place: Vector2) -> bool:
	const REACH: float = 25.0
	for segment: RoadSegment in _world.roads:
		if segment.bridge:
			for point: Vector3 in segment.points:
				if Vector2(point.x, point.z).distance_to(place) < REACH:
					return true
	return false


## Das Bett eines kleinen Teichs liegt unter Wasser und ist nicht zu sehen.
func _is_pond_bed(place: Vector2) -> bool:
	for basin: BasinData in _world.basins:
		basin.update_bounds()
		if basin.kind == BasinData.Kind.POND and basin.contains(place):
			return _world.surface_height_at(place) < basin.level
	return false


func test_paths_reach_the_pavement() -> void:
	const FARTHEST: float = 8.0
	_load_world()
	var mouths: int = 0
	for geometry: RoadGeometry in _index.geometries:
		var segment: RoadSegment = geometry.segment
		if segment.is_drivable():
			continue
		for at_end: bool in [false, true] as Array[bool]:
			var trim: float = segment.end_trim if at_end else segment.start_trim
			var mouth: PackedVector3Array = segment.end_mouth if at_end else segment.start_mouth
			if trim <= 0.0:
				continue
			mouths += 1
			var end: Vector3 = geometry.points[-1 if at_end else 0]
			check(mouth.size() == 2, "Weg bei %s hat eine Mündung" % end)
			for corner: Vector3 in mouth:
				check(corner.distance_to(end) < FARTHEST, "Mündung bei %s liegt am Wegende" % end)
	check(mouths > 200, "%d Mündungen" % mouths)


func test_main_roads_run_through_junctions() -> void:
	_load_world()
	var through: int = 0
	for junction: RoadJunction in _world.junctions:
		var arms: JunctionArms = _index.arms_of(junction)
		check(not arms.arms.is_empty(), "Kreuzung bei %s hat Straßen" % junction.center)
		if arms.through().is_empty():
			continue
		through += 1
		var target: SurfaceBuilder = SurfaceBuilder.new()
		ThroughMesher.add(target, Vector3.ZERO, junction, arms)
		for vertex: Vector3 in target.vertices:
			var ground: float = junction.height_at(Vector2(vertex.x, vertex.z), vertex.y)
			check(vertex.y >= ground, "Band bei %s liegt auf der Kreuzung" % junction.center)
	check(through > 100, "%d durchlaufende Hauptstraßen" % through)
