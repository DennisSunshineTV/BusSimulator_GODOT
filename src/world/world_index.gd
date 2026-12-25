class_name WorldIndex
extends RefCounted
## Ordnet alle Weltobjekte den Kacheln zu. Nach dem Aufbau nur noch lesend benutzt
## und deshalb aus mehreren Threads verwendbar.

const _CACHED_LEVELS: int = 24
const _CACHED_ROADS: int = 64
## Kapellen und Bildstöcke zählen nicht als Ortsmitte.
const _LEAST_CHURCH_AREA: float = 300.0
## Rand, mit dem Höfe und Gewässer in Nachbarkacheln hineinreichen.
const _YARD_RIM: float = 2.0
const _SHORE: float = 6.0

## Abschnittsteile je Kachel: (Index in [member geometries], von, bis).
var roads: Dictionary[Vector2i, Array] = {}
var junctions: Dictionary[Vector2i, Array] = {}
var buildings: Dictionary[Vector2i, Array] = {}
var points: Dictionary[Vector2i, Array] = {}
var bus_stops: Dictionary[Vector2i, Array] = {}
## Warteplätze der Haltestellen.
var platforms: Dictionary[Vector2i, Array] = {}
var lines: Dictionary[Vector2i, Array] = {}
## Teiche, Becken und Mulden in jeder Kachel, die sie samt Ufer berühren.
var basins: Dictionary[Vector2i, Array] = {}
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
# Methoden statt Lambdas: Ein Lambda hielte dieses Verzeichnis fest und mit ihm die ganze Welt.
var _levels: TileCache = TileCache.new(_create_level, _CACHED_LEVELS)
var _surfaces: TileCache = TileCache.new(_create_surfaces, _CACHED_ROADS)
var _kerbs: TileCache = TileCache.new(_create_kerbs, _CACHED_ROADS * 2)
var _waters: TileCache = TileCache.new(_create_waters, _CACHED_ROADS)
var _arms: Dictionary[RoadJunction, JunctionArms] = {}
var _road_grid: RoadGrid
var _building_grid: CellGrid


static func create(world: WorldData) -> WorldIndex:
	var index: WorldIndex = WorldIndex.new()
	index._world = world
	index.plots = PlotIndex.new(world, index)
	for segment: RoadSegment in world.roads:
		index._add_road(RoadGeometry.create(segment))
	index._road_grid = RoadGrid.of(index.geometries)
	var outlines: Array[Rect2] = []
	for route: BusRoute in world.bus_routes:
		for number: int in route.segments:
			index.bus_roads[number] = true
	for junction: RoadJunction in world.junctions:
		_add(index.junctions, junction.center, junction)
	index._arms = JunctionArms.collect(world.junctions, index.geometries)
	for building: BuildingData in world.buildings:
		building.update_bounds()
		outlines.append(building.bounds)
		var corner: Vector2 = building.footprint[0]
		if building.kind == WorldTypes.BuildingKind.CHURCH and building.bounds.get_area() > _LEAST_CHURCH_AREA:
			index._centers.append(building.bounds.get_center())
		_add(index.buildings, Vector3(corner.x, 0.0, corner.y), building)
	index._building_grid = CellGrid.create(outlines)
	for point: WorldPoint in world.points:
		_add(index.points, point.position, point)
	for stop: BusStop in world.bus_stops:
		_add(index.bus_stops, stop.position, stop)
		var platform: StopPlatform = StopPlatform.create(stop, index)
		if platform != null:
			_add(index.platforms, stop.position, platform)
	for line: LinearFeature in world.linear_features:
		index._add_line(line)
	for basin: BasinData in world.basins:
		basin.update_bounds()
		_add_area(index.basins, basin.bounds.grow(_SHORE), basin)
	for yard: YardData in world.yards:
		yard.update_bounds()
		_add_area(index.yards, yard.bounds.grow(_YARD_RIM), yard)
	PavedLots.unite(index, world.yards)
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


func _create_level(tile: Vector2i) -> GroundLevel:
	return GroundLevel.create(_world.local(), self, tile)


func _create_surfaces(tile: Vector2i) -> RoadSurfaces:
	return RoadMesher.build(_world.local(), self, tile)


func _create_kerbs(tile: Vector2i) -> KerbPlan:
	return KerbPlan.create(self, tile)


func _create_waters(tile: Vector2i) -> WaterSurfaces:
	return WaterSurfaces.create(_world.local(), self, tile)


## Sichtbare Bodenhöhe rund um eine Kachel.
func ground_level(tile: Vector2i) -> GroundLevel:
	return _levels.fetch(tile)


## Fahrbahnen, Gehwege und Böschungen einer Kachel.
func road_surfaces(tile: Vector2i) -> RoadSurfaces:
	return _surfaces.fetch(tile)


## Bäche, Teiche und Becken einer Kachel mit ihren Ufern.
func water_surfaces(tile: Vector2i) -> WaterSurfaces:
	return _waters.fetch(tile)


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


## Trägt [param item] in jede Kachel ein, die [param area] berührt.
static func _add_area(target: Dictionary[Vector2i, Array], area: Rect2, item: Variant) -> void:
	var first: Vector2i = WorldStreamer.tile_of(area.position)
	var last: Vector2i = WorldStreamer.tile_of(area.end)
	for x: int in range(first.x, last.x + 1):
		for y: int in range(first.y, last.y + 1):
			var tile: Vector2i = Vector2i(x, y)
			if not target.has(tile):
				target[tile] = []
			target[tile].append(item)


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


func _add_line(line: LinearFeature) -> void:
	for step: int in range(1, line.points.size()):
		var middle: Vector3 = (line.points[step - 1] + line.points[step]) * 0.5
		_add(lines, middle, [line, step - 1])


static func _tile_between(points_in: PackedVector3Array, step: int) -> Vector2i:
	var middle: Vector3 = (points_in[step - 1] + points_in[step]) * 0.5
	return WorldStreamer.tile_of(Vector2(middle.x, middle.z))


## Richtung von [param place] zur nächsten befahrbaren Straße; Null, wenn keine nah ist.
func direction_to_road(place: Vector2) -> Vector2:
	const FARTHEST: float = 400.0
	var reach: float = CellGrid.CELL
	while reach < FARTHEST:
		var number: int = _road_grid.nearest(place, reach, WorldTypes.LAST_DRIVABLE_CLASS)
		if number >= 0:
			return (Geometry2D.get_closest_point_to_segment(
				place, _road_grid.from[number], _road_grid.to[number]
			) - place).normalized()
		reach *= 3.0
	return Vector2.ZERO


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
	var number: int = _road_grid.nearest(place, reach, lowest)
	return _road_grid.spot_on(number, place) if number >= 0 else null


## Wie [method road_spot], doch gilt der Abstand im Raum: Unter einer Brücke zählt die Straße
## darunter, auf ihr die Brücke.
func road_spot_at(place: Vector3, reach: float) -> RoadSpot:
	var flat: Vector2 = Vector2(place.x, place.z)
	var number: int = _road_grid.nearest(flat, reach, WorldTypes.LAST_DRIVABLE_CLASS, place.y)
	return _road_grid.spot_on(number, flat) if number >= 0 else null


## Wie [method RoadGrid.lane_at]: andere Straße, auf deren Fahrbahn eine Stelle liegt.
func lane_at(
	place: Vector3, own: RoadGeometry = null, level: float = INF, gap: float = 0.0
) -> RoadSpot:
	return _road_grid.lane_at(place, own, level, gap)


## Gebäude, deren Umriss den Ausschnitt berührt.
func buildings_in(box: Rect2) -> Array[BuildingData]:
	var result: Array[BuildingData] = []
	for number: int in _building_grid.query(box):
		result.append(_world.buildings[number])
	return result


func is_inside_building(place: Vector2) -> bool:
	const SPECK: float = 0.01
	for building: BuildingData in buildings_in(Rect2(place, Vector2.ZERO).grow(SPECK)):
		if Geometry2D.is_point_in_polygon(place, building.footprint):
			return true
	return false
