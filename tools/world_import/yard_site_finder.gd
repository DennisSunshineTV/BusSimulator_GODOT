class_name YardSiteFinder
extends RefCounted
## Findet Flächen, die befestigt gehören: Parkplätze und Plätze aus OSM sowie Höfe rund um Hallen,
## Bauernhöfe, Kirchen und öffentliche Gebäude.


## Fläche vor dem Zuschnitt.
class Site:
	extends RefCounted
	var kind: WorldTypes.YardKind
	var surface: WorldTypes.Surface
	var outline: PackedVector2Array
	var variation: int
	## Nummern der Flächen in [member YardPlanner.yards].
	var pieces: PackedInt32Array = []


const _ESTATES: PackedStringArray = ["industrial", "commercial", "retail", "farmyard"]
const _INSTITUTIONS: PackedStringArray = [
	"school", "kindergarten", "hospital", "nursing_home", "fire_station", "townhall", "community_centre"
]
const _HIDDEN_PARKING: PackedStringArray = [
	"underground", "multi-storey", "rooftop", "garage_boxes", "carports", "sheds"
]
## Abstand der Hofkante vom Gebäude je Art.
const _MARGINS: Dictionary[WorldTypes.YardKind, float] = {
	WorldTypes.YardKind.BUSINESS: 8.5, WorldTypes.YardKind.WORKS: 24.0,
	WorldTypes.YardKind.LOGISTICS: 18.0, WorldTypes.YardKind.FARM: 6.0,
	WorldTypes.YardKind.PUBLIC: 5.0,
}
## Lücken bis zur doppelten Breite wachsen zu einem Hof zusammen.
const _CLOSING: float = 3.5

var sites: Array[Site] = []

var _buildings: Array[BuildingData]
## Umrisse der Gebäude; die Kennung ist die Nummer in der Gebäudeliste.
var _houses: PolygonIndex
var _is_settled: PackedByteArray = []


func _init(buildings: Array[BuildingData], houses: PolygonIndex) -> void:
	_buildings = buildings
	_houses = houses
	_is_settled.resize(buildings.size())


func find(areas: Array[OsmExtract.Area]) -> Array[Site]:
	for area: OsmExtract.Area in areas:
		_add_mapped(area)
	for area: OsmExtract.Area in areas:
		if area.tag("landuse") in _ESTATES or area.tag("amenity") in _INSTITUTIONS:
			_add_estate(area)
	_add_lone_buildings()
	return sites


func _add_site(
	kind: WorldTypes.YardKind, surface: WorldTypes.Surface, outline: PackedVector2Array, variation: int
) -> void:
	var site: Site = Site.new()
	site.kind = kind
	site.surface = surface
	site.outline = OutlineCutter.positive(outline)
	site.variation = variation
	sites.append(site)


## Parkplätze, Tankstellen und Plätze stehen mit Umriss in der Karte.
func _add_mapped(area: OsmExtract.Area) -> void:
	if area.tag("building") != "" or area.outer.size() < 3:
		return
	var variation: int = hash(area.id)
	if area.tag("amenity") == "parking":
		if area.tag("parking") in _HIDDEN_PARKING:
			return
		var is_small: bool = Polygons.area(area.outer) < 320.0
		var fallback: WorldTypes.Surface = WorldTypes.Surface.ASPHALT
		if absi(variation) % 100 < (60 if is_small else 30):
			fallback = WorldTypes.Surface.PAVING
		_add_site(WorldTypes.YardKind.PARKING, _surface_of(area, fallback), area.outer, variation)
	elif area.tag("amenity") in ["fuel", "bus_station", "car_wash"]:
		_add_site(
			WorldTypes.YardKind.BUSINESS, _surface_of(area, WorldTypes.Surface.ASPHALT), area.outer, variation
		)
	elif SportsPlanner.is_pitch(area) and SportsPlanner.surface_of(area) >= 0:
		_add_site(
			WorldTypes.YardKind.SPORTS, SportsPlanner.surface_of(area) as WorldTypes.Surface, area.outer,
			variation
		)
	elif area.tag("place") == "square" or area.tag("highway") == "pedestrian" and area.tag("area") == "yes":
		_add_site(
			WorldTypes.YardKind.SQUARE, _surface_of(area, WorldTypes.Surface.PAVING), area.outer, variation
		)


static func _surface_of(area: OsmExtract.Area, fallback: WorldTypes.Surface) -> WorldTypes.Surface:
	match area.tag("surface"):
		"asphalt", "paved":
			return WorldTypes.Surface.ASPHALT
		"paving_stones", "concrete:plates":
			return WorldTypes.Surface.PAVING
		"cobblestone", "sett", "unhewn_cobblestone":
			return WorldTypes.Surface.COBBLE
		"concrete":
			return WorldTypes.Surface.CONCRETE
		"gravel", "fine_gravel", "compacted", "unpaved", "pebblestone", "ground", "dirt", "grass":
			return WorldTypes.Surface.GRAVEL
	return fallback


## Gewerbegebiet, Bauernhof oder Schule: Höfe rund um alle Gebäude des Geländes.
func _add_estate(area: OsmExtract.Area) -> void:
	var members: Array[BuildingData] = []
	var covered: float = 0.0
	var largest: float = 0.0
	for number: int in _houses.near(RoadCorridors.bounds_of(area.outer)):
		var building: BuildingData = _buildings[number]
		if _is_settled[number] == 1 or building.kind in WorldTypes.DWELLINGS:
			continue
		if not Geometry2D.is_point_in_polygon(_houses.bounds[number].get_center(), area.outer):
			continue
		_is_settled[number] = 1
		var surface: float = Polygons.area(building.footprint)
		covered += surface
		largest = maxf(largest, surface)
		if surface > 20.0:
			members.append(building)
	if members.is_empty():
		return
	var total: float = Polygons.area(area.outer)
	var kind: WorldTypes.YardKind = WorldTypes.YardKind.BUSINESS
	if area.tag("landuse") == "farmyard":
		kind = WorldTypes.YardKind.FARM
	elif area.tag("landuse") not in _ESTATES:
		kind = WorldTypes.YardKind.PUBLIC
	elif covered < total * 0.1 and total > 30000.0:
		kind = WorldTypes.YardKind.WORKS
	elif largest > 3000.0:
		kind = WorldTypes.YardKind.LOGISTICS
	var limits: Array[PackedVector2Array] = Geometry2D.offset_polygon(area.outer, -1.2)
	for outline: PackedVector2Array in _around(members, _MARGINS[kind]):
		for limit: PackedVector2Array in limits:
			for part: PackedVector2Array in OutlineCutter.outers(Geometry2D.intersect_polygons(outline, limit)):
				_add_site(kind, _surface_for(kind, area.id), part, hash(area.id))


## Hallen, Schulen und Kirchen außerhalb solcher Gebiete.
func _add_lone_buildings() -> void:
	for number: int in _buildings.size():
		var building: BuildingData = _buildings[number]
		if _is_settled[number] == 1:
			continue
		var kind: WorldTypes.YardKind = WorldTypes.YardKind.PUBLIC
		match building.kind:
			WorldTypes.BuildingKind.INDUSTRIAL:
				kind = WorldTypes.YardKind.BUSINESS
			WorldTypes.BuildingKind.PUBLIC, WorldTypes.BuildingKind.CHURCH:
				pass
			_:
				continue
		if Polygons.area(building.footprint) < 90.0:
			continue
		for outline: PackedVector2Array in _around([building], _MARGINS[kind]):
			_add_site(kind, _surface_for(kind, building.variation), outline, building.variation)


static func _surface_for(kind: WorldTypes.YardKind, seed_value: int) -> WorldTypes.Surface:
	var choice: int = absi(hash(seed_value * 31)) % 100
	match kind:
		WorldTypes.YardKind.FARM:
			if choice < 30:
				return WorldTypes.Surface.COBBLE
			return WorldTypes.Surface.CONCRETE if choice < 65 else WorldTypes.Surface.ASPHALT
		WorldTypes.YardKind.PUBLIC:
			return WorldTypes.Surface.COBBLE if choice < 25 else WorldTypes.Surface.PAVING
		WorldTypes.YardKind.WORKS:
			return WorldTypes.Surface.CONCRETE if choice < 35 else WorldTypes.Surface.ASPHALT
	return WorldTypes.Surface.PAVING if choice < 30 else WorldTypes.Surface.ASPHALT


## Vereinigte Umgebung mehrerer Gebäude; Innenhöfe zählen mit.
static func _around(members: Array[BuildingData], margin: float) -> Array[PackedVector2Array]:
	var merged: Array[PackedVector2Array] = []
	for building: BuildingData in members:
		for grown: PackedVector2Array in Geometry2D.offset_polygon(
			building.footprint, margin + _CLOSING, Geometry2D.JOIN_MITER
		):
			var current: PackedVector2Array = OutlineCutter.positive(grown)
			var rest: Array[PackedVector2Array] = []
			for other: PackedVector2Array in merged:
				var joined: Array[PackedVector2Array] = OutlineCutter.outers(Geometry2D.merge_polygons(current, other))
				if joined.size() == 1:
					current = joined[0]
				else:
					rest.append(other)
			rest.append(current)
			merged = rest
	var result: Array[PackedVector2Array] = []
	for outline: PackedVector2Array in merged:
		result.append_array(OutlineCutter.outers(
			Geometry2D.offset_polygon(outline, -_CLOSING, Geometry2D.JOIN_MITER)
		))
	return result
