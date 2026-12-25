class_name SurroundingsBuilder
extends RefCounted
## Baut das Umland der Spielwelt aus OpenStreetMap und Höhenmodell: Gelände, Äcker, Wälder,
## Hauptstraßen, Häuser und Laternen. Alles liegt danach als fertiges Mesh vor.

const SOURCE: String = "res://data/source/surroundings"
const _MAP_STEP: float = 20.0
const _FIELD_BAND: float = 36.0


static func save(world: WorldData, extract: OsmExtract, dem: GeoTiff, projection: GeoProjection) -> Error:
	return ResourceSaver.save(
		build(world, extract, dem, projection), SurroundingsData.PATH, ResourceSaver.FLAG_COMPRESS
	)


## [param extract] sind die Kartendaten aus [constant SOURCE].
static func build(
	world: WorldData, extract: OsmExtract, dem: GeoTiff, projection: GeoProjection
) -> SurroundingsData:
	var areas: Array[OsmExtract.Area] = extract.areas()
	var ground: GroundBuilder = GroundBuilder.new(
		SurroundingsRelief.area_around(world.bounds()), _MAP_STEP
	)
	ground.paint_areas(areas)
	var roads: SurroundingsRoads = SurroundingsRoads.new(extract, world)
	roads.clear_forest(ground)
	var fields: FieldPlanner = _plan_fields(ground, areas, roads)
	var relief: SurroundingsRelief = SurroundingsRelief.new(world, dem, projection, areas.filter(_is_forest))
	roads.embed(relief)
	var houses: SurroundingsHouses = SurroundingsHouses.new(relief)
	houses.collect(areas, ground)

	var data: SurroundingsData = SurroundingsData.new()
	data.outskirts = OutskirtsBuilder.build(relief, roads, areas)
	data.terrain = relief.create_meshes()
	data.forests = SurroundingsForests.new(ground, relief).create_meshes()
	var road_mesher: SurroundingsRoadMesher = SurroundingsRoadMesher.new(relief, ground)
	data.roads = road_mesher.create_meshes(roads.courses)
	data.houses = houses.buffers
	data.house_area = houses.area
	data.lamps = road_mesher.lamps + houses.lamps
	data.map_origin = ground.raster.origin
	data.map_step = _MAP_STEP
	data.field_band = _FIELD_BAND
	var size: Vector2i = ground.raster.size
	data.ground_map = Image.create_from_data(size.x, size.y, false, Image.FORMAT_R8, _pave_trades(ground))
	data.field_map = Image.create_from_data(size.x, size.y, false, Image.FORMAT_RG8, fields.codes)
	return data


static func _is_forest(area: OsmExtract.Area) -> bool:
	return area.tag("landuse") == "forest" or area.tag("natural") == "wood"


## Jede Ackerfläche der Karte ist ein eigener Block, denn die Feldwege fehlen hier.
static func _plan_fields(
	ground: GroundBuilder, areas: Array[OsmExtract.Area], roads: SurroundingsRoads
) -> FieldPlanner:
	var planner: FieldPlanner = FieldPlanner.new(ground)
	planner.use_band(_FIELD_BAND)
	for area: OsmExtract.Area in areas:
		if area.tag("landuse") == "farmland":
			var outline: PackedVector3Array = []
			for index: int in area.outer.size() + 1:
				var corner: Vector2 = area.outer[index % area.outer.size()]
				outline.append(Vector3(corner.x, 0.0, corner.y))
			planner.add_barrier(outline, 0.0)
	for course: SurroundingsRoads.Course in roads.courses:
		var line: PackedVector3Array = []
		for place: Vector2 in course.points:
			line.append(Vector3(place.x, 0.0, place.y))
		planner.add_barrier(line, 0.0)
	planner.divide()
	return planner


## Gewerbegebiete sind aus der Ferne vor allem Dächer und Höfe.
static func _pave_trades(ground: GroundBuilder) -> PackedByteArray:
	var kinds: PackedByteArray = ground.ground.duplicate()
	for cell: int in kinds.size():
		if kinds[cell] == WorldTypes.Ground.MEADOW and ground.is_trade_cell(cell):
			kinds[cell] = WorldTypes.Ground.PAVED
	return kinds
