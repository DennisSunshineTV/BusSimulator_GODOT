class_name MapBuilder
extends RefCounted
## Vereinfacht die Spielwelt zur Karte für Hauptmenü und Fahranzeige. Jenseits des Weltrands setzen
## die Kartendaten des Umlands sie fort.

## So weit reicht die Karte über die Spielwelt hinaus, ein Vielfaches von deren Raster.
const _MARGIN: float = 2400.0
## So weit dürfen vereinfachte Linien vom Original abweichen, in Metern.
const _ROAD_TOLERANCE: float = 0.35
const _STREAM_HALF_WIDTH: float = 1.0
## Kleinere Schuppen fehlen auf der Karte, jenseits des Weltrands auch Garagen und Anbauten.
const _LEAST_BUILDING: float = 14.0
const _LEAST_OUTER_BUILDING: float = 70.0
## Weiter draußen braucht kein Haus geglättete Ränder: So nah wie dort sieht man die Karte nie.
const _WALL_REACH: float = 700.0
## Arten benannter Orte, die wichtigsten zuerst, und der Abstand zwischen zwei Namen.
const _PLACES: PackedStringArray = ["town", "village", "suburb"]
const _PLACE_SPACING: float = 1500.0


## [param detail] sind die Kartendaten der Spielwelt, [param wide] die ihrer Umgebung.
static func save(world: WorldData, detail: OsmExtract, wide: OsmExtract) -> Error:
	return ResourceSaver.save(build(world, detail, wide), MapData.PATH, ResourceSaver.FLAG_COMPRESS)


static func build(world: WorldData, detail: OsmExtract, wide: OsmExtract) -> MapData:
	var map: MapData = MapData.new()
	map.bounds = world.bounds().grow(_MARGIN)
	var areas: Array[OsmExtract.Area] = wide.areas()
	map.ground = _draw_ground(world, map.bounds, areas)
	map.lines = _draw_lines(world, map.bounds, [detail, wide])
	_draw_buildings(world, map, areas)
	_name_places(map, wide)
	return map


static func _draw_ground(world: WorldData, bounds: Rect2, areas: Array[OsmExtract.Area]) -> Image:
	var around: GroundBuilder = GroundBuilder.new(bounds, world.grid_step)
	around.paint_areas(areas)
	var size: Vector2i = around.raster.size
	var kinds: PackedByteArray = around.ground
	var first: Vector2i = Vector2i(((world.bounds().position - bounds.position) / world.grid_step).round())
	for row: int in world.grid_size.y:
		var from: int = row * world.grid_size.x
		var to: int = (first.y + row) * size.x + first.x
		for column: int in world.grid_size.x:
			kinds[to + column] = world.ground[from + column] & ~WorldData.OCCUPIED_BIT
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_L8, kinds)


## Wichtige Straßen liegen zuletzt im Mesh und damit über den anderen.
static func _draw_lines(world: WorldData, bounds: Rect2, extracts: Array[OsmExtract]) -> ArrayMesh:
	var mesh: LineMesh = LineMesh.new()
	for line: LinearFeature in world.linear_features:
		if line.kind == WorldTypes.LineKind.STREAM:
			mesh.add(_flat(line.points, _ROAD_TOLERANCE), _STREAM_HALF_WIDTH, MapData.KIND_STREAM)
	var roads: Array[RoadSegment] = world.roads.duplicate()
	var known: Dictionary[int, bool] = {}
	for extract: OsmExtract in extracts:
		for way: OsmExtract.Way in extract.ways.values():
			if known.has(way.id):
				continue
			known[way.id] = true
			if way.tag("waterway") in ["stream", "river"]:
				for piece: PackedVector2Array in _outer_pieces(extract.line_of(way), world.bounds(), bounds):
					mesh.add(simplified(piece, _ROAD_TOLERANCE), _STREAM_HALF_WIDTH, MapData.KIND_STREAM)
			elif RoadAttributes.is_road(way):
				for piece: PackedVector2Array in _outer_pieces(extract.line_of(way), world.bounds(), bounds):
					var road: RoadSegment = RoadAttributes.create_segment(way)
					for place: Vector2 in piece:
						road.points.append(Vector3(place.x, 0.0, place.y))
					roads.append(road)
	for road_class: int in range(WorldTypes.RoadClass.size() - 1, -1, -1):
		for road: RoadSegment in roads:
			if road.road_class == road_class and not road.tunnel:
				mesh.add(_flat(road.points, _ROAD_TOLERANCE), road.width * 0.5, road_class)
	return mesh.create()


## Teile einer Linie zwischen dem Rand der Spielwelt und dem der Karte.
static func _outer_pieces(line: PackedVector2Array, inner: Rect2, outer: Rect2) -> Array[PackedVector2Array]:
	const OVERLAP: float = 3.0
	var result: Array[PackedVector2Array] = []
	for part: PackedVector2Array in Geometry2D.clip_polyline_with_polygon(line, _corners(inner.grow(-OVERLAP))):
		result.append_array(Geometry2D.intersect_polyline_with_polygon(part, _corners(outer)))
	return result


static func _corners(area: Rect2) -> PackedVector2Array:
	return [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]


static func _draw_buildings(world: WorldData, map: MapData, areas: Array[OsmExtract.Area]) -> void:
	var footprints: Array[PackedVector2Array] = []
	for building: BuildingData in world.buildings:
		if Polygons.area(building.footprint) > _LEAST_BUILDING:
			footprints.append(building.footprint)
	for area: OsmExtract.Area in areas:
		if (
			area.tag("building") not in ["", "no"] and map.bounds.has_point(area.outer[0])
			and not world.bounds().has_point(area.outer[0]) and Polygons.area(area.outer) > _LEAST_OUTER_BUILDING
		):
			footprints.append(simplified(area.outer, _ROAD_TOLERANCE))

	var corners: PackedVector2Array = []
	var indices: PackedInt32Array = []
	var walls: LineMesh = LineMesh.new()
	var detailed: Rect2 = world.bounds().grow(_WALL_REACH)
	for footprint: PackedVector2Array in footprints:
		var first: int = corners.size()
		corners.append_array(footprint)
		for index: int in Geometry2D.triangulate_polygon(footprint):
			indices.append(first + index)
		if detailed.has_point(footprint[0]):
			walls.add(footprint, 0.0, MapData.KIND_WALL, true)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_INDEX] = indices
	map.buildings = ArrayMesh.new()
	map.buildings.add_surface_from_arrays(
		Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES
	)
	map.walls = walls.create()


## Liegen zwei Namen dicht beieinander, zählt nur der des größeren Orts.
static func _name_places(map: MapData, wide: OsmExtract) -> void:
	for kind: String in _PLACES:
		for node: int in wide.node_tags:
			var tags: Dictionary = wide.node_tags[node]
			if tags.get("place", "") != kind or not map.bounds.has_point(wide.positions[node]):
				continue
			var place: Vector2 = wide.positions[node]
			var is_free: bool = true
			for other: Vector2 in map.place_centers:
				is_free = is_free and other.distance_to(place) > _PLACE_SPACING
			if is_free:
				map.place_names.append(tags["name"] as String)
				map.place_centers.append(place)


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
