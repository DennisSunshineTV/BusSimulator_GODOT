class_name WorldTypes
extends RefCounted
## Aufzählungen des Weltdatenmodells. Werte werden gespeichert: nur hinten ergänzen.

enum RoadClass {
	MOTORWAY, LINK, MAIN, MINOR, LOCAL, LIVING, SERVICE, TRACK, PATH, STEPS
}
enum Surface { ASPHALT, PAVING, COBBLE, GRAVEL, DIRT, CONCRETE, CLAY, TURF, SAND }
enum Ground {
	MEADOW, LAWN, FIELD_CROP, FIELD_SOIL, FIELD_STUBBLE, FOREST, GRAVEL, PAVED, ROCK, WATER, SCRUB
}
enum BuildingKind {
	HOUSE, APARTMENTS, GARAGE, FARM, INDUSTRIAL, CHURCH, CANOPY, PUBLIC, SHED
}
enum RoofShape { FLAT, GABLED, HIPPED, SHED }
enum PointKind {
	TREE, LAMP, GIVE_WAY, STOP_SIGN, CITY_LIMIT, CROSSING, POWER_TOWER, POWER_POLE, BENCH,
	PRIORITY, SPEED_LIMIT, SPEED_END, STREET_NAME, RADIO_MAST, CLOSURE
}
enum LineKind { STREAM, FENCE, WALL, HEDGE, POWER_MAJOR, POWER_MINOR }
enum YardKind { PARKING, SQUARE, BUSINESS, WORKS, LOGISTICS, FARM, PUBLIC, SPORTS }
## Richtungspfeil auf einem Fahrstreifen.
enum Arrow { NONE, LEFT, THROUGH, RIGHT, THROUGH_LEFT, THROUGH_RIGHT, MERGE_LEFT, MERGE_RIGHT }

## Klassen, auf denen Kraftfahrzeuge regulär fahren. Nur sie bilden Kreuzungen.
const LAST_DRIVABLE_CLASS: RoadClass = RoadClass.SERVICE
const DWELLINGS: Array[BuildingKind] = [BuildingKind.HOUSE, BuildingKind.APARTMENTS]


static func is_drivable(road_class: RoadClass) -> bool:
	return road_class <= LAST_DRIVABLE_CLASS
