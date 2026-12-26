extends Node
## Erzeugt die Spielwelt aus den Quelldaten in [code]data/source[/code].
##
## Aufruf: [code]godot --headless --path . res://tools/world_import/import_world.tscn[/code]

const _SOURCE: String = "res://data/source"
const _LATITUDE: float = 50.354
const _LONGITUDE: float = 7.425
## Spielgebiet innerhalb des geladenen OSM-Ausschnitts (Meter um den Ursprung).
const _AREA: Rect2 = Rect2(-4600.0, -6640.0, 13320.0, 9280.0)
const _GRID_STEP: float = 4.0

var _started: int = Time.get_ticks_msec()
var _extract: OsmExtract
var _areas: Array[OsmExtract.Area] = []
var _ground: GroundBuilder
var _houses: BuildingCollector
var _network: RoadNetworkBuilder
var _junctions: Array[RoadJunction] = []
var _paths: PathTrimmer
var _yards: YardPlanner
var _designer: YardDesigner
var _features: FeatureCollector


func _ready() -> void:
	var projection: GeoProjection = GeoProjection.new(_LATITUDE, _LONGITUDE)
	var dem: GeoTiff = GeoTiff.open(_SOURCE.path_join("copernicus_dem.tif"))
	var result: Error = FAILED
	if dem == null:
		printerr("Höhenmodell fehlt oder ist unlesbar. Zuerst tools/download_sources.ps1 ausführen.")
	else:
		result = _import(projection, dem)
	get_tree().quit(0 if result == OK else 1)


func _import(projection: GeoProjection, dem: GeoTiff) -> Error:
	_extract = OsmExtract.load_directory(_SOURCE.path_join("osm"), projection)
	var wide: OsmExtract = OsmExtract.load_directory(SurroundingsBuilder.SOURCE, projection)
	_areas = _extract.areas()
	_step("OSM: %d Wege, %d Flächen" % [_extract.ways.size(), _areas.size()])
	var world: WorldData = WorldData.new()
	world.attribution = WorldData.ATTRIBUTION
	world.origin = Vector2(_LATITUDE, _LONGITUDE)
	_build_roads(world, _clean_elevation(projection, dem))
	_shape_land(world)
	_place_things(world)
	_ground.store(world)
	_step("Wege an Teichen abgesenkt: %d" % PathSettler.settle(world))
	var cleared: Vector2i = EntranceClearer.clear(world)
	_step("Vor Ladentüren: %d Stück Lagergut entfernt, %d Zäune geöffnet" % [cleared.x, cleared.y])
	for segment: RoadSegment in world.roads:
		for mark: StringName in segment.get_meta_list():
			segment.remove_meta(mark)

	DirAccess.make_dir_recursive_absolute(WorldData.PATH.get_base_dir())
	var result: Error = LineBuilder.save(world)
	_step("Liniennetz: %s" % error_string(result))
	if result == OK:
		result = ResourceSaver.save(world, WorldData.PATH, ResourceSaver.FLAG_COMPRESS)
		_step("Gespeichert: %s" % error_string(result))
	if result == OK:
		result = MapBuilder.save(world, _extract, wide)
		_step("Karte: %s" % error_string(result))
	if result == OK:
		result = SurroundingsBuilder.save(world, wide, dem, projection)
		_step("Umland: %s" % error_string(result))
	return result


func _clean_elevation(projection: GeoProjection, dem: GeoTiff) -> ElevationModel:
	var elevation: ElevationModel = ElevationModel.new(dem, projection, _AREA.grow(400.0))
	elevation.remove_halls(_halls(_areas))
	elevation.remove_buildings()
	elevation.remove_forest_canopy(_areas.filter(_is_forest))
	_step("Höhenmodell bereinigt")
	return elevation


## Straßen, Kreuzungen und die Gebäude, zwischen denen sie Platz finden.
func _build_roads(world: WorldData, elevation: ElevationModel) -> void:
	_ground = GroundBuilder.new(_AREA, _GRID_STEP)
	_ground.paint_areas(_areas)
	_ground.sample_elevation(elevation)
	_step("Bodenraster %s" % _ground.raster.size)
	_houses = BuildingCollector.new(_AREA)
	_houses.collect(_areas, _ground)
	_step("Musterhäuser: %d" % ShowHomes.plan(_extract, _houses, _ground))
	var trades: TradePlanner = TradePlanner.new(_houses)
	trades.plan(_extract, _areas, _AREA)
	_step("Läden und Betriebe: %d, ohne Platz: %s" % [trades.count, ", ".join(trades.homeless)])
	_network = RoadNetworkBuilder.new(_extract, _areas, elevation, _AREA)
	_network.build()
	RoadFitter.new(_houses, _ground).fit(_network.segments)
	# Erst mit den Trichtern an engen Stellen stehen die Breiten fest, aus denen Kreuzungen werden.
	JunctionBuilder.new(_network, _extract, _houses).build()
	TaperPlanner.plan(_network.segments)
	var crossroads: JunctionBuilder = JunctionBuilder.new(_network, _extract, _houses)
	crossroads.build()
	_junctions = crossroads.junctions
	TaperPlanner.settle(_network.segments)
	JunctionShaper.shape(_junctions, _network.segments)
	_paths = PathTrimmer.new(_network.segments, _junctions)
	_network.segments = _paths.trim()
	world.roads = _network.segments
	world.junctions = _junctions
	world.buildings = _houses.buildings
	_step("Straßen: %d Abschnitte, %d Kreuzungen" % [world.roads.size(), _junctions.size()])


## Gelände mit Höfen, Gewässern und Äckern.
func _shape_land(world: WorldData) -> void:
	_ground.grade_roads(world.roads, _junctions)
	_step("Dämme und Einschnitte")
	var basins: BasinPlanner = BasinPlanner.new(_ground)
	basins.collect(_areas, _AREA, world.roads, world.buildings)
	_yards = YardPlanner.new()
	for basin: BasinData in basins.basins:
		for outline: PackedVector2Array in Polygons.offset(basin.outline, BasinPlanner.GAP):
			_yards.waters.add(outline)
	_yards.plan(_areas, world.buildings, world.roads, _junctions)
	_step("Höfe: %d Flächen" % _yards.yards.size())
	_designer = YardDesigner.new(_yards)
	_designer.design_all()
	_step("Höfe eingerichtet")
	YardLeveler.new(_ground).level(_yards.yards + SportsPlanner.lawns(_areas), world.buildings)
	_ground.mark_yards(_yards.yards)
	_ground.clear_paths(world.roads)
	world.yards = _yards.yards
	_step("Höfe eingeebnet")
	_ground.mark_buildings(world.buildings)
	BasinDigger.new(_ground, basins.basins).dig()
	world.basins = basins.basins
	_features = FeatureCollector.new(_extract, _AREA)
	_features.collect(_ground)
	StreamBuilder.new(_ground, world.roads, world.yards, world.buildings, world.basins).settle(
		_features.streams(), _features.stream_tunnels
	)
	_ground.clear_roads(world.roads)
	basins.mark()
	_paths.settle_ramps(_ground)
	_step("Bäche und Gelände angepasst")
	var fields: FieldPlanner = FieldPlanner.new(_ground)
	fields.plan(world.roads, _features.streams())
	world.fields = fields.codes
	_step("Äcker: %d Blöcke" % fields.blocks.size())
	_houses.settle(_ground)


## Alles, was auf dem fertigen Boden steht.
func _place_things(world: WorldData) -> void:
	var roadside: RoadsideIndex = RoadsideIndex.new(world.roads, _junctions)
	var points: PointBuilder = PointBuilder.new(_extract, _AREA, _houses, roadside, _ground)
	points.collect()
	for lamp: Vector4 in _designer.lamps:
		points.add_point(WorldTypes.PointKind.LAMP, Vector2(lamp.x, lamp.y), Vector2(lamp.z, lamp.w))
	for tree: Vector2 in _designer.trees:
		points.add_point(WorldTypes.PointKind.TREE, tree, Vector2.ZERO)
	var fixtures: FixturePlanner = FixturePlanner.new(points, _yards, _ground)
	fixtures.plan(_extract, _areas, _AREA)
	var sports: SportsPlanner = SportsPlanner.new(fixtures)
	sports.plan(_areas, _AREA)
	GravePlanner.new(fixtures, points, _features, _yards, _ground).plan(_areas, _AREA)
	world.fixtures = fixtures.places
	world.fixture_kinds = fixtures.kinds
	world.courts = sports.courts
	_features.open_roads(roadside)
	world.linear_features = _features.lines
	_step("Gegenstände: %d" % fixtures.places.size())
	points.furnish_roads(world.roads)
	SignPlanner.new(points, _extract).plan(world.roads, _junctions)
	var closures: ClosurePlanner = ClosurePlanner.new()
	closures.plan(world.roads, _AREA)
	points.points.append_array(closures.points)
	world.points = points.points
	_step("Sperren am Rand: %d, offene Straßenenden: %d" % [closures.points.size(), closures.open_ends])
	var stops: StopCollector = StopCollector.new(_extract, _AREA, roadside, _ground, _houses)
	stops.collect(world.roads, closures.closed)
	world.bus_stops = stops.stops
	world.bus_routes = stops.routes
	_step("Objekte: %d Gebäude, %d Punkte, %d Haltestellen, %d Linienwege" % [
		world.buildings.size(), world.points.size(), world.bus_stops.size(), world.bus_routes.size()
	])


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


func _step(text: String) -> void:
	print("%6.1f s  %s" % [(Time.get_ticks_msec() - _started) / 1000.0, text])
