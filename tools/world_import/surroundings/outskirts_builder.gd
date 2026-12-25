class_name OutskirtsBuilder
extends RefCounted
## Streifen rings um das Spielgebiet, in dem Bäume und Häuser so genau sind wie darin. Er liegt als
## eigene kleine Welt vor, die nur das enthält, was man über den Rand hinweg sieht.

const WIDTH: float = 1024.0
const _STEP: float = 8.0


static func build(
	relief: SurroundingsRelief, roads: SurroundingsRoads, areas: Array[OsmExtract.Area]
) -> WorldData:
	var ground: GroundBuilder = GroundBuilder.new(relief.bounds.grow(WIDTH), _STEP)
	ground.paint_areas(areas)
	roads.occupy(ground)
	_take_heights(ground, relief)
	var houses: BuildingCollector = BuildingCollector.new(relief.bounds.grow(WIDTH))
	houses.collect(areas, ground)
	houses.buildings = houses.buildings.filter(
		func(building: BuildingData) -> bool: return not relief.is_inside(building.footprint[0])
	)
	ground.mark_buildings(houses.buildings)
	houses.settle(ground)
	_seal_inside(ground, relief)
	var result: WorldData = WorldData.new()
	ground.store(result)
	result.buildings = houses.buildings
	return result


static func _take_heights(ground: GroundBuilder, relief: SurroundingsRelief) -> void:
	for cell: int in ground.heights.size():
		var place: Vector2 = ground.raster.position_of(
			cell % ground.raster.size.x, floori(cell / float(ground.raster.size.x))
		)
		ground.heights[cell] = relief.height_at(place)


## Im Spielgebiet selbst wächst und steht nichts aus diesem Streifen.
static func _seal_inside(ground: GroundBuilder, relief: SurroundingsRelief) -> void:
	for cell: int in ground.ground.size():
		var place: Vector2 = ground.raster.position_of(
			cell % ground.raster.size.x, floori(cell / float(ground.raster.size.x))
		)
		if relief.is_inside(place):
			ground.ground[cell] = WorldTypes.Ground.PAVED | WorldData.OCCUPIED_BIT
