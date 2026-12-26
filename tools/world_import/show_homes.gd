class_name ShowHomes
extends RefCounted
## Fertighausausstellungen: Die Musterhäuser liegen im Gewerbegebiet und tragen in OSM kein Merkmal,
## nur ihre Straße heißt danach. Ohne Eingriff stünden dort Hallen auf Asphalt.

const _STREET: String = "Musterhaus"
## So weit steht ein Musterhaus höchstens von seiner Straße entfernt, gemessen ab der Hausmitte.
const _REACH: float = 34.0
const _SMALLEST: float = 65.0
const _LARGEST: float = 310.0
## Rasenfläche ringsum.
const _GARDEN: float = 13.0


## Macht die Häuser zu Wohnhäusern mit Rasen und liefert ihre Zahl.
static func plan(extract: OsmExtract, houses: BuildingCollector, ground: GroundBuilder) -> int:
	var streets: EdgeIndex = EdgeIndex.new()
	for way: OsmExtract.Way in extract.ways.values():
		if way.tags.has("highway") and _STREET in String(way.tags.get("name", "") as String):
			var line: PackedVector2Array = extract.line_of(way)
			for index: int in range(1, line.size()):
				streets.add(line[index - 1], line[index], 0)
	var count: int = 0
	for building: BuildingData in houses.buildings:
		if building.kind != WorldTypes.BuildingKind.INDUSTRIAL:
			continue
		var surface: float = Polygons.area(building.footprint)
		if surface < _SMALLEST or surface > _LARGEST or not _is_near(streets, building):
			continue
		count += 1
		building.kind = WorldTypes.BuildingKind.HOUSE
		building.levels = 1 if posmod(building.variation, 10) < 3 else 2
		building.roof = _roof_for(building.variation)
		for garden: PackedVector2Array in Polygons.offset(building.footprint, _GARDEN):
			ground.raster.fill_polygon(ground.ground, garden, [], WorldTypes.Ground.LAWN)
	return count


static func _is_near(streets: EdgeIndex, building: BuildingData) -> bool:
	var middle: Vector2 = Vector2.ZERO
	for corner: Vector2 in building.footprint:
		middle += corner / building.footprint.size()
	for edge: int in streets.near(middle, _REACH):
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
			middle, streets.starts[edge], streets.ends[edge]
		)
		if closest.distance_to(middle) < _REACH:
			return true
	return false


## Hersteller zeigen alle Bauformen: Satteldach, Stadtvilla und Bungalow mit Flachdach.
static func _roof_for(variation: int) -> WorldTypes.RoofShape:
	var choice: int = posmod(hash(variation * 7), 10)
	if choice < 5:
		return WorldTypes.RoofShape.GABLED
	return WorldTypes.RoofShape.HIPPED if choice < 8 else WorldTypes.RoofShape.FLAT
