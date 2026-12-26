class_name TradePlanner
extends RefCounted
## Ordnet Läden, Praxen und Betriebe aus der Karte ihren Gebäuden zu. Geschäfte tragen ihren Namen
## in schlichter Schrift ohne Firmenzeichen, Praxen und Handwerker nur ihre Branche.

## Branchen mit Schaufenster.
const _SHOPS: Dictionary[String, String] = {
	"shop=bakery": "Bäckerei", "shop=butcher": "Metzgerei", "shop=supermarket": "Supermarkt",
	"shop=convenience": "Lebensmittel", "shop=hairdresser": "Friseur", "shop=optician": "Optik",
	"shop=florist": "Blumen", "shop=clothes": "Mode", "shop=stationery": "Schreibwaren",
	"shop=electronics": "Elektro", "shop=beverages": "Getränkemarkt", "shop=tea": "Teeladen",
	"shop=honey": "Imkerei", "shop=car": "Autohaus", "shop=agrarian": "Landhandel",
	"shop=doityourself": "Baumarkt", "shop=wholesale": "Großhandel", "shop=furniture": "Möbel",
	"shop=beauty": "Kosmetik", "shop=kiosk": "Kiosk", "shop=chemist": "Drogerie",
	"shop=shoes": "Schuhe", "shop=bicycle": "Fahrräder", "shop=travel_agency": "Reisebüro",
	"shop=farm": "Hofladen", "shop=gift": "Geschenke", "shop=jewelry": "Schmuck",
	"shop=locksmith": "Schlüsseldienst", "amenity=pharmacy": "Apotheke", "amenity=bank": "Bank",
	"amenity=cafe": "Café", "amenity=ice_cream": "Eiscafé", "amenity=fast_food": "Imbiss",
	"amenity=post_office": "Postfiliale", "office=insurance": "Versicherung",
	"amenity=fuel": "Tankstelle", "shop=yes": "Geschäft",
}
## Betriebe und Einrichtungen, die nur ein Schild haben.
const _SIGNS: Dictionary[String, String] = {
	"amenity=restaurant": "Restaurant", "amenity=pub": "Gaststätte", "amenity=bar": "Bar",
	"amenity=doctors": "Arztpraxis", "amenity=dentist": "Zahnarztpraxis",
	"amenity=clinic": "Praxisklinik", "amenity=veterinary": "Tierarztpraxis",
	"amenity=townhall": "Rathaus", "amenity=fire_station": "Feuerwehr", "amenity=school": "Schule",
	"amenity=kindergarten": "Kindertagesstätte", "amenity=car_wash": "Autowäsche",
	"amenity=driving_school": "Fahrschule", "amenity=community_centre": "Bürgerhaus",
	"shop=car_repair": "KFZ-Werkstatt", "shop=tyres": "Reifenservice", "shop=gas": "Gase",
	"office=physician": "Praxis", "office=therapist": "Praxis", "office=accountant": "Steuerberatung",
	"office=tax_advisor": "Steuerberatung", "office=lawyer": "Rechtsanwälte",
	"office=estate_agent": "Immobilien", "craft=carpenter": "Schreinerei",
	"craft=plasterer": "Stuckateur", "craft=gardener": "Gartenbau", "craft=beekeeper": "Imkerei",
	"craft=electrician": "Elektrotechnik", "craft=plumber": "Sanitär", "craft=painter": "Malerbetrieb",
	"craft=roofer": "Dachdecker", "craft=stand_builder": "Messebau", "tourism=hotel": "Hotel",
	"tourism=guest_house": "Pension", "amenity=events_venue": "Kulturscheune",
}
const _HALL: String = "Kulturhalle"
## Nur diese Schilder zeigen den Namen aus der Karte.
const _NAMED: PackedStringArray = [
	"amenity=restaurant", "amenity=pub", "amenity=bar", "tourism=hotel", "tourism=guest_house",
]
const _CUISINES: Dictionary[String, String] = {
	"pizza": "Pizzeria", "italian": "Ristorante", "greek": "Taverne", "german": "Gasthaus",
	"regional": "Gasthaus", "kebab": "Kebap-Haus", "chinese": "Asia-Restaurant",
	"asian": "Asia-Restaurant",
}
const _HOSTS: Array[WorldTypes.BuildingKind] = [
	WorldTypes.BuildingKind.HOUSE, WorldTypes.BuildingKind.APARTMENTS,
	WorldTypes.BuildingKind.INDUSTRIAL, WorldTypes.BuildingKind.PUBLIC, WorldTypes.BuildingKind.FARM,
]

var count: int = 0

var _houses: BuildingCollector


func _init(houses: BuildingCollector) -> void:
	_houses = houses


func plan(extract: OsmExtract, areas: Array[OsmExtract.Area], bounds: Rect2) -> void:
	# Gebäude, die selbst als Laden eingetragen sind, gehen vor; Einträge darin sind Untermieter.
	for area: OsmExtract.Area in areas:
		if area.tag("building").is_empty() and area.tag("shop").is_empty():
			continue
		var middle: Vector2 = RoadCorridors.bounds_of(area.outer).get_center()
		if bounds.has_point(middle):
			_assign(area.tags, middle)
	for id: int in extract.node_tags:
		if bounds.has_point(extract.positions[id]):
			_assign(extract.node_tags[id], extract.positions[id])
	for building: BuildingData in _houses.buildings:
		if building.trade.is_empty() and building.name.contains(_HALL):
			building.trade = _HALL
			building.brand = building.name
			count += 1


func _assign(tags: Dictionary, place: Vector2) -> void:
	for key: String in ["shop", "amenity", "craft", "office", "tourism"] as Array[String]:
		if not tags.has(key):
			continue
		var name: String = "%s=%s" % [key, tags[key]]
		if not _SHOPS.has(name) and not _SIGNS.has(name):
			continue
		var is_shop: bool = _SHOPS.has(name)
		var title: String = str(tags.get("name", "")) if is_shop or name in _NAMED else ""
		var host: BuildingData = _host_at(place, is_shop)
		if host == null:
			_add_annex(place, name, title)
			return
		if host.kind == WorldTypes.BuildingKind.FARM:
			# Ohne Hausnummer hielt der Import das Haus für eine Scheune.
			host.kind = WorldTypes.BuildingKind.HOUSE
		host.has_shop = is_shop
		host.trade = _SHOPS[name] if is_shop else _SIGNS[name]
		host.brand = title
		var cuisine: String = str(tags.get("cuisine", "")).get_slice(";", 0)
		if key == "amenity" and _CUISINES.has(cuisine) and tags[key] in ["restaurant", "fast_food"]:
			host.trade = _CUISINES[cuisine]
		count += 1
		return


## Laden in einem Gebäude, das schon einem anderen gehört.
func _add_annex(place: Vector2, name: String, title: String) -> void:
	if not _SHOPS.has(name):
		return
	for building: BuildingData in _houses.buildings:
		if building.annex.is_empty() and Geometry2D.is_point_in_polygon(place, building.footprint):
			building.annex = _SHOPS[name]
			building.annex_brand = title
			count += 1
			return


## Gebäude, in dem ein Eintrag liegt, sonst das nächste noch freie in wenigen Metern Umkreis.
func _host_at(place: Vector2, is_shop: bool) -> BuildingData:
	const REACH: float = 14.0
	var best: float = REACH
	var result: BuildingData = null
	for edge: int in _houses.walls.near(place, REACH):
		var building: BuildingData = _houses.buildings[_houses.walls.owners[edge]]
		if building.kind not in _HOSTS:
			continue
		var is_taken: bool = not building.trade.is_empty() and (building.has_shop or not is_shop)
		if Geometry2D.is_point_in_polygon(place, building.footprint):
			return null if is_taken else building
		if is_taken:
			continue
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
			place, _houses.walls.starts[edge], _houses.walls.ends[edge]
		)
		if closest.distance_to(place) < best:
			best = closest.distance_to(place)
			result = building
	return result
