class_name WorldIndex
extends RefCounted
## Ordnet alle Weltobjekte den Kacheln zu. Nach dem Aufbau nur noch lesend benutzt
## und deshalb aus mehreren Threads verwendbar.

const _CACHED_LEVELS: int = 24
const _CACHED_ROADS: int = 64
## Kapellen und Bildstöcke zählen nicht als Ortsmitte.
const _LEAST_CHURCH_AREA: float = 300.0

## Abschnittsteile je Kachel: (Index in [member geometries], von, bis).
var roads: Dictionary[Vector2i, Array] = {}
var junctions: Dictionary[Vector2i, Array] = {}
var buildings: Dictionary[Vector2i, Array] = {}
var points: Dictionary[Vector2i, Array] = {}
var bus_stops: Dictionary[Vector2i, Array] = {}
## Warteplätze der Haltestellen.
var platforms: Dictionary[Vector2i, Array] = {}
var lines: Dictionary[Vector2i, Array] = {}
var water: Dictionary[Vector2i, Array] = {}
## Höfe in jeder Kachel, die sie samt Rand berühren.
var yards: Dictionary[Vector2i, Array] = {}
## Nummern in [member WorldData.fixtures].
var fixtures: Dictionary[Vector2i, PackedInt32Array] = {}
var courts: Dictionary[Vector2i, Array] = {}
var geometries: Array[RoadGeometry] = []
## Straßen, auf denen eine Buslinie verkehrt (Index in [member geometries]).
var bus_roads: Dictionary[int, bool] = {}
## Gestaltete Grundstücke je Kachel.
var plots: PlotIndex
## Kirchen markieren die alten Ortskerne.
var _centers: PackedVector2Array = []

var _world: WorldData
var _levels: TileCache = TileCache.new(
	func(tile: Vector2i) -> GroundLevel: return GroundLevel.create(_world, self, tile), _CACHED_LEVELS
)
var _surfaces: TileCache = TileCache.new(
	func(tile: Vector2i) -> RoadSurfaces: return RoadMesher.build(_world, self, tile), _CACHED_ROADS
)
var _kerbs: TileCache = TileCache.new(
	func(tile: Vector2i) -> KerbPlan: return KerbPlan.create(self, tile), _CACHED_ROADS * 2
)
var _streams: TileCache = TileCache.new(
	func(tile: Vector2i) -> StreamSurfaces: return StreamSurfaces.create(_world, self, tile), _CACHED_ROADS
)
var _arms: Dictionary[RoadJunction, JunctionArms] = {}
## Umgrenzung der Mittellinie je Eintrag in [member roads].
var _part_bounds: Dictionary[Vector3i, Rect2] = {}


static func create(world: WorldData) -> WorldIndex:
	var index: WorldIndex = WorldIndex.new()
	index._world = world
	index.plots = PlotIndex.new(world, index)
	for segment: RoadSegment in world.roads:
		index._add_road(RoadGeometry.create(segment))
	for route: BusRoute in world.bus_routes:
		for number: int in route.segments:
			index.bus_roads[number] = true
	for junction: RoadJunction in world.junctions:
		_add(index.junctions, junction.center, junction)
	index._arms = JunctionArms.collect(world.junctions, index.geometries)
	for building: BuildingData in world.buildings:
		building.update_bounds()
		var corner: Vector2 = building.footprint[0]
		if building.kind == WorldTypes.BuildingKind.CHURCH and building.bounds.get_area() > _LEAST_CHURCH_AREA:
			index._centers.append(building.bounds.get_center())
		_add(index.buildings, Vector3(corner.x, 0.0, corner.y), building)
	for point: WorldPoint in world.points:
		_add(index.points, point.position, point)
	for stop: BusStop in world.bus_stops:
		_add(index.bus_stops, stop.position, stop)
		var platform: StopPlatform = StopPlatform.create(stop, index)
		if platform != null:
			_add(index.platforms, stop.position, platform)
	for line: LinearFeature in world.linear_features:
		index._add_line(line)
	for area: PackedVector3Array in world.water_areas:
		_add(index.water, area[0], area)
	for yard: YardData in world.yards:
		index._add_yard(yard)
	for number: int in world.fixtures.size():
		var tile: Vector2i = WorldStreamer.tile_of(Vector2(world.fixtures[number].x, world.fixtures[number].y))
		if not index.fixtures.has(tile):
			index.fixtures[tile] = PackedInt32Array()
		index.fixtures[tile].append(number)
	for court: CourtData in world.courts:
		_add(index.courts, Vector3(court.center.x, 0.0, court.center.y), court)
	return index


## 1 rund um die Kirche, 0 ab gut 600 m Entfernung.
func centrality(place: Vector2) -> float:
	var nearest: float = INF
	for center: Vector2 in _centers:
		nearest = minf(nearest, center.distance_to(place))
	return clampf(1.0 - (nearest - 110.0) / 500.0, 0.0, 1.0)


## Sichtbare Bodenhöhe rund um eine Kachel.
func ground_level(tile: Vector2i) -> GroundLevel:
	return _levels.fetch(tile)


## Fahrbahnen, Gehwege und Böschungen einer Kachel.
func road_surfaces(tile: Vector2i) -> RoadSurfaces:
	return _surfaces.fetch(tile)


## Bäche einer Kachel mit ihren Ufern.
func stream_surfaces(tile: Vector2i) -> StreamSurfaces:
	return _streams.fetch(tile)


## Absenkungen und Haltestellenborde rund um eine Kachel.
func kerb_plan(tile: Vector2i) -> KerbPlan:
	return _kerbs.fetch(tile)


func arms_of(junction: RoadJunction) -> JunctionArms:
	return _arms[junction]


## Merkmale der wichtigsten Straße an einer Kreuzung.
func character_of(junction: RoadJunction) -> StreetCharacter:
	var main: RoadGeometry = _arms[junction].main()
	return main.character if main != null else geometries[0].character


static func items(source: Dictionary[Vector2i, Array], tile: Vector2i) -> Array:
	return source.get(tile, [])


static func _add(target: Dictionary[Vector2i, Array], at: Vector3, item: Variant) -> void:
	var tile: Vector2i = WorldStreamer.tile_of(Vector2(at.x, at.z))
	if not target.has(tile):
		target[tile] = []
	target[tile].append(item)


func _add_yard(yard: YardData) -> void:
	const RIM: float = 2.0
	yard.update_bounds()
	var area: Rect2 = yard.bounds.grow(RIM)
	var first: Vector2i = WorldStreamer.tile_of(area.position)
	var last: Vector2i = WorldStreamer.tile_of(area.end)
	for x: int in range(first.x, last.x + 1):
		for y: int in range(first.y, last.y + 1):
			var tile: Vector2i = Vector2i(x, y)
			if not yards.has(tile):
				yards[tile] = []
			yards[tile].append(yard)


## Hof an einer Stelle oder [code]null[/code].
func yard_at(place: Vector2) -> YardData:
	for yard: YardData in items(yards, WorldStreamer.tile_of(place)):
		if yard.contains(place):
			return yard
	return null


## Ob eine Hecke im Ort steht und geschnitten wird, statt am Feldrand zu wuchern.
func is_trimmed(hedge: LinearFeature) -> bool:
	var middle: Vector3 = hedge.points[floori(hedge.points.size() * 0.5)]
	return _world.ground_at(Vector2(middle.x, middle.z)) in [
		WorldTypes.Ground.LAWN, WorldTypes.Ground.PAVED
	]


## Standhöhe auf Gehweg, Fahrbahn, Hof oder Gelände.
func standing_height(place: Vector2) -> float:
	var spot: RoadSpot = road_spot(place, 9.0)
	if spot != null:
		var height: float = spot.standing_height(kerb_plan(WorldStreamer.tile_of(place)))
		if not is_nan(height):
			return height
	if yard_at(place) != null:
		return ground_level(WorldStreamer.tile_of(place)).deck_height_at(place)
	return _world.height_at(place)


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
	var points_here: PackedVector3Array = geometries[part.x].points
	var bounds: Rect2 = Rect2(points_here[part.y].x, points_here[part.y].z, 0.0, 0.0)
	for step: int in range(part.y + 1, part.z + 1):
		bounds = bounds.expand(Vector2(points_here[step].x, points_here[step].z))
	_part_bounds[part] = bounds


func _add_line(line: LinearFeature) -> void:
	for step: int in range(1, line.points.size()):
		var middle: Vector3 = (line.points[step - 1] + line.points[step]) * 0.5
		_add(lines, middle, [line, step - 1])


static func _tile_between(points_in: PackedVector3Array, step: int) -> Vector2i:
	var middle: Vector3 = (points_in[step - 1] + points_in[step]) * 0.5
	return WorldStreamer.tile_of(Vector2(middle.x, middle.z))


## Richtung von [param place] zur nächsten befahrbaren Straße; Null, wenn keine nah ist.
func direction_to_road(place: Vector2) -> Vector2:
	var nearest: Vector2 = Vector2.ZERO
	var best: float = INF
	var home: Vector2i = WorldStreamer.tile_of(place)
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			var tile: Vector2i = home + Vector2i(x, y)
			if WorldStreamer.tile_rect(tile).grow(20.0).has_point(place) or best == INF:
				for part: Vector3i in items(roads, tile):
					var geometry: RoadGeometry = geometries[part.x]
					if not geometry.segment.is_drivable():
						continue
					for index: int in range(part.y, part.z + 1):
						var point: Vector3 = geometry.points[index]
						var offset: Vector2 = Vector2(point.x, point.z) - place
						var distance: float = offset.length_squared()
						if distance < best:
							best = distance
							nearest = offset
	return nearest.normalized()


## Straße, an der ein Gebäude liegt. Zufahrten und Parkwege zählen nur, wenn die nächste
## richtige Straße deutlich weiter entfernt ist.
func street_spot(place: Vector2, reach: float) -> RoadSpot:
	const DETOUR: float = 14.0
	var nearest: RoadSpot = road_spot(place, reach)
	if nearest == null or nearest.geometry.segment.road_class != WorldTypes.RoadClass.SERVICE:
		return nearest
	var street: RoadSpot = road_spot(
		place, minf(absf(nearest.offset) + DETOUR, reach), WorldTypes.RoadClass.LIVING
	)
	return street if street != null else nearest


## Nächste Stelle auf einer befahrbaren Straße oder [code]null[/code]. Straßen unterhalb von
## [param lowest] bleiben unbeachtet.
func road_spot(
	place: Vector2, reach: float,
	lowest: WorldTypes.RoadClass = WorldTypes.LAST_DRIVABLE_CLASS
) -> RoadSpot:
	var best: float = reach
	var spot: RoadSpot = null
	var home: Vector2i = WorldStreamer.tile_of(place)
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			var tile: Vector2i = home + Vector2i(x, y)
			if not WorldStreamer.tile_rect(tile).grow(reach + 8.0).has_point(place):
				continue
			for part: Vector3i in items(roads, tile):
				if not _part_bounds[part].grow(best).has_point(place):
					continue
				var geometry: RoadGeometry = geometries[part.x]
				if geometry.segment.road_class > lowest:
					continue
				for index: int in range(part.y + 1, part.z + 1):
					var a: Vector2 = Vector2(geometry.points[index - 1].x, geometry.points[index - 1].z)
					var b: Vector2 = Vector2(geometry.points[index].x, geometry.points[index].z)
					var closest: Vector2 = Geometry2D.get_closest_point_to_segment(place, a, b)
					var distance: float = closest.distance_to(place)
					if distance >= best:
						continue
					best = distance
					if spot == null:
						spot = RoadSpot.new()
					spot.geometry = geometry
					spot.number = part.x
					spot.distance = lerpf(
						geometry.distances[index - 1], geometry.distances[index],
						a.distance_to(closest) / maxf(a.distance_to(b), 0.001)
					)
					var side: Vector2 = Vector2(geometry.sides[index].x, geometry.sides[index].z)
					spot.offset = (place - closest).dot(side)
					# An Knicken steht der Versatz schräg zur Querrichtung; es zählt der
					# wahre Abstand. Nur hinter den Straßenenden bleibt die Projektion.
					if spot.distance > 0.01 and spot.distance < geometry.length() - 0.01:
						spot.offset = distance if spot.offset >= 0.0 else -distance
	return spot


func is_inside_building(place: Vector2) -> bool:
	var home: Vector2i = WorldStreamer.tile_of(place)
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			for building: BuildingData in items(buildings, home + Vector2i(x, y)):
				if (
					building.bounds.has_point(place)
					and Geometry2D.is_point_in_polygon(place, building.footprint)
				):
					return true
	return false
