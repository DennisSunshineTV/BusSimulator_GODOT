extends TestCase
## Prüft Bewuchs, Schilder und Straßenausstattung an der echten Spielwelt.

const _TILES: Array[Vector2i] = [
	Vector2i(-10, 1), Vector2i(-16, 3), Vector2i(9, -3), Vector2i(-5, 0), Vector2i(12, -5)
]

static var _world: WorldData
static var _index: WorldIndex
static var _plots: PlotIndex


func _load_world() -> void:
	if _world == null:
		_world = load(WorldData.PATH)
		_index = WorldIndex.create(_world)
		_plots = PlotIndex.new(_world, _index)


## Ob die Stelle auf einer Fahrbahn liegt; hinter einem Straßenende zählt nicht.
func _is_on_road(place: Vector2) -> bool:
	var spot: RoadSpot = _index.road_spot(place, 9.0)
	return (
		spot != null and absf(spot.offset) < spot.geometry.segment.width * 0.5
		and spot.distance > 0.0 and spot.distance < spot.geometry.length()
	)


## Weltpositionen (x, z) aller Pflanzen einer Kachel, sortiert.
func _plants(tile: Vector2i, parts: int) -> PackedVector2Array:
	var result: PackedVector2Array = []
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	var batches: Dictionary[Vector3i, TreePlacer.Batch] = TreePlacer.new(_world, _index, _plots).place(tile, parts)
	for key: Vector3i in batches:
		var buffer: PackedFloat32Array = batches[key].buffer
		@warning_ignore("integer_division")
		var stride: int = buffer.size() / batches[key].count()
		for at: int in range(0, buffer.size(), stride):
			result.append(corner + Vector2(buffer[at + 3], buffer[at + 11]))
	result.sort()
	return result


func test_near_and_far_plants_match() -> void:
	_load_world()
	for tile: Vector2i in _TILES:
		var near: PackedVector2Array = _plants(tile, 4)
		var far: PackedVector2Array = _plants(tile, 1)
		check(not near.is_empty(), "Bewuchs in Kachel %s" % tile)
		check_equal(near, far, "Gleiche Pflanzen nah und fern in %s" % tile)


func test_plants_keep_roads_and_buildings_free() -> void:
	_load_world()
	var on_road: PackedVector2Array = []
	var in_building: PackedVector2Array = []
	var checked: int = 0
	for tile: Vector2i in _TILES:
		for place: Vector2 in _plants(tile, 1):
			checked += 1
			if _is_on_road(place):
				on_road.append(place)
			if _index.is_inside_building(place):
				in_building.append(place)
	check(checked > 500, "Genug Pflanzen geprüft: %d" % checked)
	check(on_road.is_empty(), "Pflanzen auf Fahrbahnen: %s" % on_road)
	check(in_building.is_empty(), "Pflanzen in Gebäuden: %s" % in_building)


func test_all_sign_kinds_are_present() -> void:
	_load_world()
	var counts: Dictionary[WorldTypes.PointKind, int] = {}
	for point: WorldPoint in _world.points:
		counts[point.kind] = counts.get(point.kind, 0) + 1
	for kind: WorldTypes.PointKind in [
		WorldTypes.PointKind.GIVE_WAY, WorldTypes.PointKind.STOP_SIGN,
		WorldTypes.PointKind.CITY_LIMIT, WorldTypes.PointKind.PRIORITY,
		WorldTypes.PointKind.SPEED_LIMIT, WorldTypes.PointKind.STREET_NAME,
		WorldTypes.PointKind.LAMP, WorldTypes.PointKind.CROSSING,
	] as Array[WorldTypes.PointKind]:
		check(counts.has(kind), "Art %s vorhanden" % WorldTypes.PointKind.find_key(kind))


func test_street_furniture_keeps_carriageway_free() -> void:
	_load_world()
	var blocked: Dictionary[String, int] = {}
	var example: Vector3 = Vector3.ZERO
	for point: WorldPoint in _world.points:
		if point.kind in [
			WorldTypes.PointKind.CROSSING, WorldTypes.PointKind.TREE,
			WorldTypes.PointKind.POWER_POLE, WorldTypes.PointKind.POWER_TOWER
		]:
			continue
		var place: Vector2 = Vector2(point.position.x, point.position.z)
		if _is_on_road(place) or _index.is_inside_building(place):
			var label: String = WorldTypes.PointKind.find_key(point.kind)
			blocked[label] = blocked.get(label, 0) + 1
			example = point.position
	check(blocked.is_empty(), "Im Weg: %s, z. B. %s" % [blocked, example])


func test_paths_end_at_the_road_edge() -> void:
	_load_world()
	var inside: PackedVector3Array = []
	for geometry: RoadGeometry in _index.geometries:
		if geometry.segment.is_drivable():
			continue
		for end: Vector3 in [geometry.points[0], geometry.points[-1]] as Array[Vector3]:
			var spot: RoadSpot = _index.road_spot(Vector2(end.x, end.z), 9.0)
			if (
				spot != null and absf(spot.offset) < spot.geometry.segment.width * 0.5 - 0.3
				and absf(spot.at(0.0, 0.0).y - end.y) < 1.5
				and spot.distance > 0.1 and spot.distance < spot.geometry.length() - 0.1
			):
				inside.append(end)
	check(inside.is_empty(), "Wegenden auf der Fahrbahn: %s" % inside)


func test_road_spot_finds_position() -> void:
	_load_world()
	for number: int in range(0, _index.geometries.size(), 97):
		var geometry: RoadGeometry = _index.geometries[number]
		if not geometry.segment.is_drivable() or geometry.length() < 20.0:
			continue
		var place: Vector3 = geometry.sample(geometry.length() * 0.5, 0.0)
		var spot: RoadSpot = _index.road_spot(Vector2(place.x, place.z), 9.0)
		check(spot != null, "Stelle gefunden")
		if spot != null:
			var found: Vector3 = spot.at(0.0, 0.0)
			check_near(Vector2(found.x, found.z).distance_to(Vector2(place.x, place.z)), 0.0, 0.1, "Abstand")


func test_props_build_with_labels() -> void:
	_load_world()
	var materials: WorldMaterials = WorldMaterials.new()
	var layer: PropLayer = PropLayer.new(_world, _index, materials, 420.0)
	var stop: BusStop = _world.bus_stops[0]
	var tile: Vector2i = WorldStreamer.tile_of(Vector2(stop.position.x, stop.position.z))
	var content: PropLayer.Content = layer.build(tile)
	check(content != null, "Ausstattung vorhanden")
	if content == null:
		return
	var texts: PackedStringArray = []
	var area: Rect2 = Rect2(Vector2.ZERO, Vector2.ONE * WorldStreamer.TILE_SIZE).grow(20.0)
	for label: LabelSpec in content.labels:
		texts.append(label.text)
		var at: Vector3 = label.transform.origin
		check(area.has_point(Vector2(at.x, at.z)), "Schrift %s liegt in der Kachel" % label.text)
	check(texts.has(stop.name), "Haltestellenname %s" % stop.name)
