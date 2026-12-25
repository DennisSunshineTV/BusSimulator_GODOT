extends Node
## Erzeugt die Spielwelt aus den Quelldaten in [code]data/source[/code].
##
## Aufruf: [code]godot --headless --path . res://tools/world_import/import_world.tscn[/code]

const _SOURCE: String = "res://data/source"
const _LATITUDE: float = 50.354
const _LONGITUDE: float = 7.425
## Spielgebiet innerhalb des geladenen OSM-Ausschnitts (Meter um den Ursprung).
const _AREA: Rect2 = Rect2(-4600.0, -2640.0, 9200.0, 5280.0)
const _GRID_STEP: float = 4.0
const _HORIZON_AREA: Rect2 = Rect2(-14000.0, -12000.0, 28000.0, 24000.0)
const _HORIZON_STEP: float = 200.0

var _started: int = Time.get_ticks_msec()


func _ready() -> void:
	var world: WorldData = _import()
	var result: Error = FAILED
	if world != null:
		DirAccess.make_dir_recursive_absolute(WorldData.PATH.get_base_dir())
		result = ResourceSaver.save(world, WorldData.PATH, ResourceSaver.FLAG_COMPRESS)
		_step("Gespeichert: %s" % error_string(result))
		if result == OK:
			result = LineBuilder.save(world)
			_step("Liniennetz: %s" % error_string(result))
		if result == OK:
			result = MapBuilder.save(world)
			_step("Karte: %s" % error_string(result))
	get_tree().quit(0 if result == OK else 1)


func _import() -> WorldData:
	var projection: GeoProjection = GeoProjection.new(_LATITUDE, _LONGITUDE)
	var dem: GeoTiff = GeoTiff.open(_SOURCE.path_join("copernicus_dem.tif"))
	if dem == null:
		printerr("Höhenmodell fehlt oder ist unlesbar. Zuerst tools/download_sources.ps1 ausführen.")
		return null
	var extract: OsmExtract = OsmExtract.load_directory(_SOURCE.path_join("osm"), projection)
	var areas: Array[OsmExtract.Area] = extract.areas()
	_step("OSM: %d Wege, %d Flächen" % [extract.ways.size(), areas.size()])

	var elevation: ElevationModel = ElevationModel.new(dem, projection, _AREA.grow(400.0))
	elevation.remove_halls(_halls(areas))
	elevation.remove_buildings()
	elevation.remove_forest_canopy(areas.filter(_is_forest))
	_step("Höhenmodell bereinigt")

	var ground: GroundBuilder = GroundBuilder.new(_AREA, _GRID_STEP)
	ground.paint_areas(areas)
	ground.sample_elevation(elevation)
	_step("Bodenraster %s" % ground.raster.size)

	var objects: ObjectBuilder = ObjectBuilder.new(extract, _AREA)
	objects.collect_buildings(areas, ground)
	var network: RoadNetworkBuilder = RoadNetworkBuilder.new(extract, elevation, _AREA)
	network.build()
	objects.fit_roads(network.segments, ground)
	JunctionBuilder.new(network, extract).build()
	TaperPlanner.plan(network.segments)
	var crossroads: JunctionBuilder = JunctionBuilder.new(network, extract)
	crossroads.build()
	TaperPlanner.settle(network.segments)
	JunctionShaper.shape(crossroads.junctions, network.segments)
	var paths: PathTrimmer = PathTrimmer.new(network.segments, crossroads.junctions)
	network.segments = paths.trim()
	_step("Straßen: %d Abschnitte, %d Kreuzungen" % [
		network.segments.size(), crossroads.junctions.size()
	])

	ground.grade_roads(network.segments, crossroads.junctions)
	var yards: YardPlanner = YardPlanner.new()
	yards.plan(areas, objects.buildings, network.segments, crossroads.junctions)
	var designer: YardDesigner = YardDesigner.new(yards)
	designer.design_all()
	YardLeveler.new(ground).level(yards.yards + SportsPlanner.lawns(areas), objects.buildings)
	ground.mark_yards(yards.yards)
	ground.clear_paths(network.segments)
	_step("Höfe: %d Flächen" % yards.yards.size())
	ground.mark_buildings(objects.buildings)
	objects.collect_lines(ground)
	StreamBuilder.new(ground, network.segments, yards.yards, objects.buildings).settle(
		objects.lines.filter(_is_stream), objects.stream_tunnels
	)
	paths.settle_ramps(ground)
	_step("Gelände angepasst")
	var fields: FieldPlanner = FieldPlanner.new(ground)
	fields.plan(network.segments, objects.lines.filter(_is_stream))
	_step("Äcker: %d Blöcke" % fields.blocks.size())

	objects.ground_buildings(ground)
	objects.index_roads(network.segments, crossroads.junctions)
	objects.collect_points(ground)
	_furnish_yards(designer, objects, ground)
	var fixtures: FixturePlanner = FixturePlanner.new(objects, yards, ground)
	fixtures.plan(extract, areas, _AREA)
	var sports: SportsPlanner = SportsPlanner.new(fixtures)
	sports.plan(areas, _AREA)
	GravePlanner.new(fixtures, objects, yards, ground).plan(areas, _AREA)
	_step("Gegenstände: %d" % fixtures.places.size())
	var trades: TradePlanner = TradePlanner.new(objects)
	trades.plan(extract, areas, _AREA)
	_step("Läden und Betriebe: %d" % trades.count)
	objects.furnish_roads(network.segments, ground)
	SignPlanner.new(objects, extract, ground).plan(network.segments, crossroads.junctions)
	objects.collect_bus_stops(network.segments, ground)
	_step("Objekte: %d Gebäude, %d Punkte, %d Haltestellen, %d Linienwege" % [
		objects.buildings.size(), objects.points.size(),
		objects.bus_stops.size(), objects.bus_routes.size()
	])

	var world: WorldData = WorldData.new()
	world.attribution = WorldData.ATTRIBUTION
	world.origin = Vector2(_LATITUDE, _LONGITUDE)
	_store_grid(world, ground)
	world.fields = fields.codes
	_store_horizon(world, dem, projection)
	world.roads = network.segments
	world.junctions = crossroads.junctions
	world.buildings = objects.buildings
	world.yards = yards.yards
	world.points = objects.points
	world.fixtures = fixtures.places
	world.fixture_kinds = fixtures.kinds
	world.courts = sports.courts
	world.bus_stops = objects.bus_stops
	world.bus_routes = objects.bus_routes
	world.linear_features = objects.lines
	for area: OsmExtract.Area in areas:
		if area.tag("natural") == "water" and _AREA.has_point(area.outer[0]):
			world.water_areas.append(_level_polygon(area.outer, ground))
	for segment: RoadSegment in world.roads:
		segment.remove_meta(&"sidewalk")
		segment.remove_meta(&"bus")
		segment.remove_meta(TaperPlanner.SQUEEZED)
	return world


static func _furnish_yards(
	designer: YardDesigner, objects: ObjectBuilder, ground: GroundBuilder
) -> void:
	for lamp: Vector4 in designer.lamps:
		objects.add_point(
			WorldTypes.PointKind.LAMP, Vector2(lamp.x, lamp.y), Vector2(lamp.z, lamp.w), ground
		)
	for tree: Vector2 in designer.trees:
		objects.add_point(WorldTypes.PointKind.TREE, tree, Vector2.ZERO, ground)


func _store_grid(world: WorldData, ground: GroundBuilder) -> void:
	world.grid_origin = ground.raster.origin
	world.grid_size = ground.raster.size
	world.grid_step = ground.raster.step
	world.ground = ground.ground
	var lowest: float = INF
	for height: float in ground.heights:
		lowest = minf(lowest, height)
	world.height_base = floorf(lowest) - 1.0
	world.heights.resize(ground.heights.size() * 2)
	for cell: int in ground.heights.size():
		world.heights.encode_u16(
			cell * 2, roundi((ground.heights[cell] - world.height_base) * 100.0)
		)


func _store_horizon(world: WorldData, dem: GeoTiff, projection: GeoProjection) -> void:
	var raster: Raster = Raster.new(_HORIZON_AREA, _HORIZON_STEP)
	world.horizon_origin = raster.origin
	world.horizon_size = raster.size
	world.horizon_step = raster.step
	for row: int in raster.size.y:
		for column: int in raster.size.x:
			var geographic: Vector2 = projection.unproject(raster.position_of(column, row))
			world.horizon_heights.append(dem.sample(geographic.x, geographic.y))


## Wasserflächen sind eben: Pegel knapp unter dem tiefsten Uferpunkt.
func _level_polygon(ring: PackedVector2Array, ground: GroundBuilder) -> PackedVector3Array:
	var level: float = INF
	for point: Vector2 in ring:
		level = minf(level, ground.height_at(point))
	var result: PackedVector3Array = []
	for point: Vector2 in ring:
		result.append(Vector3(point.x, level - 0.1, point.y))
	return result


## Gebäude, die das Höhenmodell als Hügel zeigt.
static func _halls(areas: Array[OsmExtract.Area]) -> Array[PackedVector2Array]:
	const LEAST_AREA: float = 900.0
	var result: Array[PackedVector2Array] = []
	for area: OsmExtract.Area in areas:
		if area.tag("building") != "" and Polygons.area(area.outer) > LEAST_AREA:
			result.append(area.outer)
	return result


static func _is_forest(area: OsmExtract.Area) -> bool:
	return area.tag("landuse") == "forest" or area.tag("natural") == "wood"


static func _is_stream(line: LinearFeature) -> bool:
	return line.kind == WorldTypes.LineKind.STREAM


func _step(text: String) -> void:
	print("%6.1f s  %s" % [(Time.get_ticks_msec() - _started) / 1000.0, text])
