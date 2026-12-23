class_name WorldIndex
extends RefCounted
## Ordnet alle Weltobjekte den Kacheln zu. Nach dem Aufbau nur noch lesend benutzt
## und deshalb aus mehreren Threads verwendbar.

## Abschnittsteile je Kachel: (Index in [member geometries], von, bis).
var roads: Dictionary[Vector2i, Array] = {}
var junctions: Dictionary[Vector2i, Array] = {}
var buildings: Dictionary[Vector2i, Array] = {}
var points: Dictionary[Vector2i, Array] = {}
var bus_stops: Dictionary[Vector2i, Array] = {}
var lines: Dictionary[Vector2i, Array] = {}
var water: Dictionary[Vector2i, Array] = {}
var geometries: Array[RoadGeometry] = []


static func create(world: WorldData) -> WorldIndex:
	var index: WorldIndex = WorldIndex.new()
	for segment: RoadSegment in world.roads:
		index._add_road(RoadGeometry.create(segment))
	for junction: RoadJunction in world.junctions:
		_add(index.junctions, junction.center, junction)
	for building: BuildingData in world.buildings:
		var corner: Vector2 = building.footprint[0]
		_add(index.buildings, Vector3(corner.x, 0.0, corner.y), building)
	for point: WorldPoint in world.points:
		_add(index.points, point.position, point)
	for stop: BusStop in world.bus_stops:
		_add(index.bus_stops, stop.position, stop)
	for line: LinearFeature in world.linear_features:
		index._add_line(line)
	for area: PackedVector3Array in world.water_areas:
		_add(index.water, area[0], area)
	return index


static func items(source: Dictionary[Vector2i, Array], tile: Vector2i) -> Array:
	return source.get(tile, [])


static func _add(target: Dictionary[Vector2i, Array], at: Vector3, item: Variant) -> void:
	var tile: Vector2i = WorldStreamer.tile_of(Vector2(at.x, at.z))
	if not target.has(tile):
		target[tile] = []
	target[tile].append(item)


func _add_road(geometry: RoadGeometry) -> void:
	geometries.append(geometry)
	var from: int = 0
	var current: Vector2i = _tile_between(geometry.points, 1)
	for step: int in range(2, geometry.points.size()):
		var tile: Vector2i = _tile_between(geometry.points, step)
		if tile != current:
			_add_part(current, Vector3i(geometries.size() - 1, from, step - 1))
			from = step - 1
			current = tile
	_add_part(current, Vector3i(geometries.size() - 1, from, geometry.points.size() - 1))


func _add_part(tile: Vector2i, part: Vector3i) -> void:
	if not roads.has(tile):
		roads[tile] = []
	roads[tile].append(part)


func _add_line(line: LinearFeature) -> void:
	for step: int in range(1, line.points.size()):
		var middle: Vector3 = (line.points[step - 1] + line.points[step]) * 0.5
		_add(lines, middle, [line, step - 1])


static func _tile_between(points_in: PackedVector3Array, step: int) -> Vector2i:
	var middle: Vector3 = (points_in[step - 1] + points_in[step]) * 0.5
	return WorldStreamer.tile_of(Vector2(middle.x, middle.z))
