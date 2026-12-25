class_name MapBuilder
extends RefCounted
## Vereinfacht die Spielwelt zur Karte für Hauptmenü und Fahranzeige.

## So weit dürfen vereinfachte Linien vom Original abweichen, in Metern.
const _ROAD_TOLERANCE: float = 0.35
const _WALL_TOLERANCE: float = 0.4
const _STREAM_HALF_WIDTH: float = 1.0
## Kleinere Schuppen fehlen auf der Karte.
const _LEAST_BUILDING: float = 14.0


static func save(world: WorldData) -> Error:
	return ResourceSaver.save(build(world), MapData.PATH, ResourceSaver.FLAG_COMPRESS)


static func build(world: WorldData) -> MapData:
	var map: MapData = MapData.new()
	map.bounds = world.bounds()
	map.ground = _draw_ground(world)
	map.lines = _draw_lines(world)
	_draw_buildings(world, map)
	_name_villages(world, map)
	return map


static func _draw_ground(world: WorldData) -> Image:
	var kinds: PackedByteArray = world.ground.duplicate()
	for index: int in kinds.size():
		kinds[index] &= ~WorldData.OCCUPIED_BIT
	return Image.create_from_data(world.grid_size.x, world.grid_size.y, false, Image.FORMAT_L8, kinds)


## Wichtige Straßen liegen zuletzt im Mesh und damit über den anderen.
static func _draw_lines(world: WorldData) -> ArrayMesh:
	var mesh: LineMesh = LineMesh.new()
	for line: LinearFeature in world.linear_features:
		if line.kind == WorldTypes.LineKind.STREAM:
			mesh.add(_flat(line.points, _ROAD_TOLERANCE), _STREAM_HALF_WIDTH, MapData.KIND_STREAM)
	for road_class: int in range(WorldTypes.RoadClass.size() - 1, -1, -1):
		for road: RoadSegment in world.roads:
			if road.road_class == road_class and not road.tunnel:
				mesh.add(_flat(road.points, _ROAD_TOLERANCE), road.width * 0.5, road_class)
	return mesh.create()


static func _draw_buildings(world: WorldData, map: MapData) -> void:
	var corners: PackedVector2Array = []
	var indices: PackedInt32Array = []
	var walls: LineMesh = LineMesh.new()
	for building: BuildingData in world.buildings:
		if Polygons.area(building.footprint) < _LEAST_BUILDING:
			continue
		var first: int = corners.size()
		corners.append_array(building.footprint)
		for index: int in Geometry2D.triangulate_polygon(building.footprint):
			indices.append(first + index)
		walls.add(building.footprint, 0.0, MapData.KIND_WALL, true)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_INDEX] = indices
	map.buildings = ArrayMesh.new()
	map.buildings.add_surface_from_arrays(
		Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES
	)
	map.walls = walls.create()


## Der Name steht in der Mitte aller Haltestellen eines Orts.
static func _name_villages(world: WorldData, map: MapData) -> void:
	const LEAST_STOPS: int = 4
	var sums: Dictionary[String, Vector3] = {}
	for stop: BusStop in world.bus_stops:
		var sum: Vector3 = sums.get(stop.village, Vector3.ZERO)
		sums[stop.village] = sum + Vector3(stop.position.x, 1.0, stop.position.z)
	for village: String in sums:
		var sum: Vector3 = sums[village]
		if not village.is_empty() and sum.y >= LEAST_STOPS:
			map.village_names.append(village)
			map.village_places.append(Vector2(sum.x, sum.z) / sum.y)


## Punkte von oben gesehen, ohne die überflüssigen auf geraden Stücken.
static func _flat(points: PackedVector3Array, tolerance: float) -> PackedVector2Array:
	var line: PackedVector2Array = []
	for point: Vector3 in points:
		line.append(Vector2(point.x, point.z))
	return simplified(line, tolerance)


## Verfahren von Douglas und Peucker.
static func simplified(line: PackedVector2Array, tolerance: float) -> PackedVector2Array:
	if line.size() < 3:
		return line
	var keeps: PackedByteArray = []
	keeps.resize(line.size())
	keeps[0] = 1
	keeps[-1] = 1
	var open: Array[Vector2i] = [Vector2i(0, line.size() - 1)]
	while not open.is_empty():
		var part: Vector2i = open.pop_back()
		var farthest: int = -1
		var most: float = tolerance
		for index: int in range(part.x + 1, part.y):
			var near: Vector2 = Geometry2D.get_closest_point_to_segment(line[index], line[part.x], line[part.y])
			var away: float = near.distance_to(line[index])
			if away > most:
				most = away
				farthest = index
		if farthest > 0:
			keeps[farthest] = 1
			open.append(Vector2i(part.x, farthest))
			open.append(Vector2i(farthest, part.y))
	var result: PackedVector2Array = []
	for index: int in line.size():
		if keeps[index] == 1:
			result.append(line[index])
	return result
