class_name StreetCharacter
extends RefCounted
## Merkmale, die sich durch eine ganze Straße ziehen: Alter der Decke, Rinne und Gehwegbelag.

## Platten, drei Reihen Kleinpflaster oder zwei Reihen größerer Steine.
enum Gutter { NONE, PLATES, SETTS, ROWS }
enum Walk { SLABS, PAVERS, TARMAC }

## Alter der Fahrbahndecke je Straßenklasse, von frisch (0) bis vielfach geflickt (1).
const _AGES: Dictionary[WorldTypes.RoadClass, Vector2] = {
	WorldTypes.RoadClass.MOTORWAY: Vector2(0.1, 0.45), WorldTypes.RoadClass.MAIN: Vector2(0.15, 0.8),
	WorldTypes.RoadClass.MINOR: Vector2(0.2, 0.95), WorldTypes.RoadClass.SERVICE: Vector2(0.35, 1.0),
}
const _USUAL_AGE: Vector2 = Vector2(0.1, 1.0)
const _LOT_AGE: Vector2 = Vector2(0.1, 0.95)
## Unbenannte Straßen wechseln ihre Merkmale etwa in diesem Abstand.
const _LOT: float = 350.0

var age: float
var gutter: Gutter
var walk: Walk
## Unveränderliche Zufallsbasis von 0 bis 1.
var variation: float


## Merkmale eines Platzes, siehe [PavedLots].
static func of_lot(corner: Vector2) -> StreetCharacter:
	return _roll(hash(corner), _LOT_AGE)


static func of(segment: RoadSegment) -> StreetCharacter:
	var lot: Vector3i = Vector3i((segment.points[0] / _LOT).round())
	var key: int = hash([segment.road_class, segment.ref, lot.x, lot.z])
	if not segment.name.is_empty():
		key = hash(segment.name)
	return _roll(key, _AGES.get(segment.road_class, _USUAL_AGE) as Vector2)


static func _roll(key: int, ages: Vector2) -> StreetCharacter:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = key
	var result: StreetCharacter = StreetCharacter.new()
	result.age = lerpf(ages.x, ages.y, random.randf())
	result.gutter = random.rand_weighted([0.22, 0.28, 0.28, 0.22]) as Gutter
	result.walk = random.rand_weighted([0.32, 0.46, 0.22]) as Walk
	result.variation = random.randf()
	return result
