extends TestCase
## Prüft das Umland: Es schließt lückenlos an das Spielgebiet an und ragt nirgends hinein.

static var _world: WorldData = load(WorldData.PATH)
static var _data: SurroundingsData = load(SurroundingsData.PATH)


func test_terrain_meets_the_edge() -> void:
	const TOUCH: float = 0.01
	var bounds: Rect2 = _world.bounds()
	var seam: Dictionary[Vector2i, bool] = {}
	for mesh: ArrayMesh in _data.terrain:
		for vertex: Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			var place: Vector2 = Vector2(vertex.x, vertex.z)
			var is_on_edge: bool = bounds.grow(TOUCH).has_point(place) and not bounds.grow(-TOUCH).has_point(place)
			if is_on_edge and absf(vertex.y - _world.height_at(place)) < 0.02:
				seam[Vector2i(((place - bounds.position) / _world.grid_step).round())] = true
	# Je Rasterschritt der Spielwelt ein Punkt auf gleicher Höhe, sonst klaffen dort Lücken.
	var steps: Vector2i = Vector2i((bounds.size / _world.grid_step).round())
	check_equal(seam.size(), (steps.x + steps.y) * 2, "Punkte am Rand")


## Eine Schürze des Umlands reicht unter den Rand. Sie darf dort nirgends hervorschauen, auch nicht
## über Gruben.
func test_apron_stays_below_the_world() -> void:
	var bounds: Rect2 = _world.bounds()
	var checked: int = 0
	var worst: float = -INF
	var where: Vector2 = Vector2.ZERO
	for mesh: ArrayMesh in _data.terrain:
		var arrays: Array = mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if not mesh.get_aabb().intersects(AABB(
			Vector3(bounds.position.x, -100.0, bounds.position.y), Vector3(bounds.size.x, 2000.0, bounds.size.y)
		)):
			continue
		for corner: int in range(0, indices.size(), 3):
			var a: Vector3 = vertices[indices[corner]]
			var b: Vector3 = vertices[indices[corner + 1]]
			var c: Vector3 = vertices[indices[corner + 2]]
			for weights: Vector3 in [
				Vector3.ONE / 3.0, Vector3(0.7, 0.15, 0.15), Vector3(0.15, 0.7, 0.15), Vector3(0.15, 0.15, 0.7)
			] as Array[Vector3]:
				var spot: Vector3 = a * weights.x + b * weights.y + c * weights.z
				var place: Vector2 = Vector2(spot.x, spot.z)
				if not bounds.has_point(place):
					continue
				checked += 1
				var above: float = spot.y - _world.height_at(place)
				if above > worst:
					worst = above
					where = place
	check(checked > 10000, "%d Stellen geprüft" % checked)
	check(worst < 0.0, "Umland liegt bei %s %.2f m über dem Gelände" % [where, worst])


## Hinter dem Rand geht jede Hauptstraße an derselben Stelle weiter.
func test_roads_continue_behind_the_edge() -> void:
	const GAP: float = 1.0
	var starts: PackedVector3Array = []
	var near: Rect2 = _world.bounds().grow(12.0)
	for mesh: ArrayMesh in _data.roads:
		var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for corner: int in range(0, vertices.size(), 2):
			var middle: Vector3 = (vertices[corner] + vertices[corner + 1]) * 0.5
			if near.has_point(Vector2(middle.x, middle.z)):
				starts.append(middle)
	var checked: int = 0
	var uses: Dictionary[int, int] = {}
	for road: RoadSegment in _world.roads:
		for node: int in [road.start_node, road.end_node] as Array[int]:
			uses[node] = uses.get(node, 0) + 1
	for road: RoadSegment in _world.roads:
		if road.road_class not in [WorldTypes.RoadClass.MOTORWAY, WorldTypes.RoadClass.MAIN]:
			continue
		for at_end: bool in [false, true] as Array[bool]:
			var end: Vector3 = road.points[-1 if at_end else 0]
			var is_last: bool = uses[road.end_node if at_end else road.start_node] == 1
			if not is_last or _world.bounds().has_point(Vector2(end.x, end.z)):
				continue
			checked += 1
			var gap: float = INF
			for start: Vector3 in starts:
				gap = minf(gap, start.distance_to(end))
			check(gap < GAP, "%s endet bei %s, Umland erst %.1f m weiter" % [road.ref, end, gap])
	check(checked >= 12, "%d Straßenenden geprüft" % checked)


## Zwei Ebenen mit Häusern und Bäumen teilen sich den Rand; keine ragt in die andere.
func test_outskirts_stay_outside() -> void:
	var bounds: Rect2 = _world.bounds()
	check(_data.outskirts.buildings.size() > 1000, "%d Häuser" % _data.outskirts.buildings.size())
	check(_data.outskirts.bounds().encloses(bounds.grow(500.0)), "Streifen umschließt das Spielgebiet")
	for building: BuildingData in _data.outskirts.buildings:
		check(not bounds.has_point(building.footprint[0]), "Haus im Spielgebiet: %s" % building.footprint[0])
	var tile: Vector2i = WorldStreamer.tile_of(Vector2(-440.0, bounds.position.y))
	check(WorldStreamer.tile_rect(tile).intersects(bounds), "Kachel liegt auf dem Rand")
	for is_inner: bool in [true, false] as Array[bool]:
		var world: WorldData = _world if is_inner else _data.outskirts
		var index: WorldIndex = WorldIndex.create(world)
		var corner: Vector2 = WorldStreamer.tile_rect(tile).position
		var batches: Dictionary[Vector3i, TreePlacer.Batch] = TreePlacer.new(world, index, index.plots).place(tile, 1)
		for batch: TreePlacer.Batch in batches.values():
			for at: int in range(0, batch.buffer.size(), TreePlacer.Batch.STRIDE):
				var place: Vector2 = corner + Vector2(batch.buffer[at + 3], batch.buffer[at + 11])
				check(bounds.has_point(place) == is_inner, "Pflanze bei %s auf der falschen Seite" % place)


func test_houses_and_lamps_are_valid() -> void:
	const HIGHEST: float = 90.0
	var houses: int = 0
	for buffer: PackedFloat32Array in _data.houses:
		check_equal(buffer.size() % SurroundingsData.HOUSE_STRIDE, 0, "Werte je Haus")
		for at: int in range(0, buffer.size(), SurroundingsData.HOUSE_STRIDE):
			houses += 1
			var place: Vector2 = Vector2(buffer[at + 3], buffer[at + 11])
			check(_data.house_area.grow(400.0).has_point(place), "Haus außerhalb: %s" % place)
			check(is_finite(buffer[at + 7]), "Höhe bei %s" % place)
	check(houses > 10000, "%d Häuser" % houses)
	check(_data.lamps.size() > 1000, "%d Laternen" % _data.lamps.size())
	for lamp: Vector3 in _data.lamps:
		check(lamp.y > 40.0 and lamp.y < 700.0 + HIGHEST, "Laterne bei %s" % lamp)


func test_maps_describe_the_same_area() -> void:
	check_equal(_data.ground_map.get_format(), Image.FORMAT_R8, "Format der Bodenkarte")
	check_equal(_data.field_map.get_format(), Image.FORMAT_RG8, "Format der Ackerkarte")
	var size: Vector2 = Vector2(_data.ground_map.get_size() - Vector2i.ONE) * _data.map_step
	check(Rect2(_data.map_origin, size).encloses(_data.outskirts.bounds()), "Bodenkarte deckt den Streifen ab")
	var kinds: Dictionary[int, bool] = {}
	for kind: int in _data.ground_map.get_data():
		kinds[kind] = true
	for kind: int in kinds:
		check(kind <= WorldTypes.Ground.size(), "Bodenart %d" % kind)
	check(kinds.size() >= 6, "%d Bodenarten" % kinds.size())
