class_name TradeCatalog
extends RefCounted
## Übersetzt Einträge der Karte in die Branchen des Spiels. Geschäfte tragen ihren Namen in schlichter
## Schrift ohne Firmenzeichen, Praxen und Handwerker nur ihre Branche.


## Ein Laden, eine Praxis oder ein Betrieb aus der Karte.
class Entry:
	extends RefCounted
	var place: Vector2
	var trade: String
	var title: String
	## Ob das Geschäft Schaufenster hat.
	var is_shop: bool
	## Ob der Eintrag selbst ein Gebäude ist, nicht nur ein Punkt darin.
	var is_building: bool = false

	func is_same_as(other: Entry) -> bool:
		return (
			trade == other.trade and (title.is_empty() or other.title.is_empty() or title == other.title)
			or not title.is_empty() and title == other.title
		)


## Branchen mit Schaufenster.
const _SHOPS: Dictionary[String, String] = {
	"shop=bakery": "Bäckerei", "shop=butcher": "Metzgerei", "shop=supermarket": "Supermarkt",
	"shop=convenience": "Lebensmittel", "shop=deli": "Feinkost", "shop=food": "Lebensmittel",
	"shop=beverages": "Getränkemarkt", "shop=alcohol": "Weinhandel", "shop=wine": "Weinhandel",
	"shop=tea": "Teeladen", "shop=coffee": "Kaffeeladen", "shop=honey": "Imkerei", "shop=farm": "Hofladen",
	"shop=confectionery": "Süßwaren", "shop=chocolate": "Süßwaren", "shop=pastry": "Süßwaren",
	"shop=kiosk": "Kiosk", "shop=tobacco": "Tabakwaren", "shop=stationery": "Schreibwaren",
	"shop=books": "Buchhandlung", "shop=newsagent": "Schreibwaren",
	"shop=clothes": "Mode", "shop=fashion": "Mode", "shop=boutique": "Mode", "shop=shoes": "Schuhe",
	"shop=bag": "Taschen", "shop=jewelry": "Schmuck", "shop=gift": "Geschenke", "shop=tailor": "Schneiderei",
	"shop=department_store": "Kaufhaus", "shop=variety_store": "Sonderposten", "shop=toys": "Spielwaren",
	"shop=baby_goods": "Babymarkt", "shop=party": "Partybedarf", "shop=craft": "Bastelbedarf",
	"shop=pet": "Tierbedarf", "shop=pet_grooming": "Hundesalon", "shop=sports": "Sport", "shop=outdoor": "Outdoor",
	"shop=fishing": "Angelbedarf", "shop=bicycle": "Fahrräder", "shop=chemist": "Drogerie",
	"shop=cosmetics": "Kosmetik", "shop=beauty": "Kosmetik", "shop=hairdresser": "Friseur",
	"shop=massage": "Massage", "shop=tattoo": "Tattoo", "shop=optician": "Optik", "healthcare=optometrist": "Optik",
	"shop=hearing_aids": "Hörgeräte", "shop=medical_supply": "Sanitätshaus", "amenity=pharmacy": "Apotheke",
	"shop=electronics": "Elektro", "shop=electrical": "Elektro", "shop=appliance": "Elektro",
	"shop=computer": "Computer", "shop=telecommunication": "Mobilfunk", "shop=mobile_phone": "Mobilfunk",
	"shop=photo": "Foto", "shop=houseware": "Haushaltswaren", "shop=furniture": "Möbel", "shop=kitchen": "Küchen",
	"shop=bed": "Betten", "shop=flooring": "Bodenbeläge", "shop=tiles": "Fliesen", "shop=window_blind": "Sonnenschutz",
	"shop=curtain": "Sonnenschutz", "shop=fireplace": "Kaminöfen", "shop=bathroom_furnishing": "Badstudio",
	"shop=florist": "Blumen", "shop=garden_centre": "Gartencenter", "shop=agrarian": "Landhandel",
	"shop=doityourself": "Baumarkt", "shop=hardware": "Eisenwaren", "shop=paint": "Farben",
	"shop=trade": "Baustoffe", "shop=wholesale": "Großhandel", "shop=power_tools": "Werkzeug",
	"shop=tool_hire": "Werkzeugverleih", "shop=welding": "Schweißtechnik", "shop=locksmith": "Schlüsseldienst",
	"shop=car": "Autohaus", "shop=motorcycle": "Motorräder", "shop=caravan": "Wohnmobile",
	"shop=trailer": "Anhänger", "shop=car_parts": "Autoteile", "shop=travel_agency": "Reisebüro",
	"shop=insurance": "Versicherung", "office=insurance": "Versicherung", "shop=yes": "Geschäft",
	"amenity=bank": "Bank", "amenity=post_office": "Postfiliale", "amenity=fuel": "Tankstelle",
	"amenity=cafe": "Café", "amenity=ice_cream": "Eiscafé", "amenity=fast_food": "Imbiss",
	"amenity=car_rental": "Autovermietung", "leisure=fitness_centre": "Fitnessstudio",
}
## Betriebe und Einrichtungen, die nur ein Schild haben.
const _SIGNS: Dictionary[String, String] = {
	"amenity=restaurant": "Restaurant", "amenity=pub": "Gaststätte", "amenity=bar": "Bar",
	"amenity=biergarten": "Biergarten",
	"amenity=doctors": "Arztpraxis", "amenity=dentist": "Zahnarztpraxis",
	"amenity=clinic": "Praxisklinik", "amenity=veterinary": "Tierarztpraxis",
	"amenity=townhall": "Rathaus", "amenity=fire_station": "Feuerwehr", "amenity=school": "Schule",
	"amenity=college": "Volkshochschule", "amenity=dancing_school": "Tanzschule",
	"amenity=kindergarten": "Kindertagesstätte", "amenity=childcare": "Kindertagesstätte",
	"amenity=car_wash": "Autowäsche", "amenity=vehicle_inspection": "Prüfstelle",
	"amenity=driving_school": "Fahrschule", "amenity=community_centre": "Bürgerhaus",
	"shop=car_repair": "KFZ-Werkstatt", "shop=tyres": "Reifenservice", "shop=gas": "Gase",
	"shop=storage_rental": "Lagerräume", "office=physician": "Praxis", "office=therapist": "Praxis",
	"healthcare=physiotherapist": "Physiotherapie", "healthcare=alternative": "Praxis",
	"office=accountant": "Steuerberatung", "office=tax_advisor": "Steuerberatung",
	"office=lawyer": "Rechtsanwälte", "office=estate_agent": "Immobilien", "office=government": "Verwaltung",
	"office=employment_agency": "Jobcenter", "office=construction_company": "Hausbau",
	"craft=carpenter": "Schreinerei", "craft=joiner": "Schreinerei", "craft=plasterer": "Stuckateur",
	"craft=gardener": "Gartenbau", "craft=beekeeper": "Imkerei", "craft=electrician": "Elektrotechnik",
	"craft=plumber": "Sanitär", "craft=hvac": "Heizung & Sanitär", "craft=painter": "Malerbetrieb",
	"craft=roofer": "Dachdecker", "craft=stand_builder": "Messebau", "craft=metal_construction": "Metallbau",
	"craft=builder": "Bauunternehmen", "craft=cleaning": "Gebäudereinigung", "craft=winery": "Weingut",
	"craft=caterer": "Catering", "craft=fence_maker": "Zaunbau", "tourism=hotel": "Hotel",
	"tourism=guest_house": "Pension", "tourism=hostel": "Pension", "tourism=museum": "Museum",
	"amenity=events_venue": "Kulturscheune",
}
## Nur diese Schilder zeigen den Namen aus der Karte.
const _NAMED: PackedStringArray = [
	"amenity=restaurant", "amenity=pub", "amenity=bar", "amenity=biergarten", "tourism=hotel",
	"tourism=guest_house", "tourism=museum", "shop=car_repair", "shop=tyres",
]
const _CUISINES: Dictionary[String, String] = {
	"pizza": "Pizzeria", "italian": "Ristorante", "greek": "Taverne", "german": "Gasthaus",
	"regional": "Gasthaus", "kebab": "Kebap-Haus", "chinese": "Asia-Restaurant",
	"asian": "Asia-Restaurant", "thai": "Asia-Restaurant", "vietnamese": "Asia-Restaurant",
	"sushi": "Asia-Restaurant", "japanese": "Asia-Restaurant",
}
const _KEYS: PackedStringArray = ["shop", "amenity", "craft", "office", "tourism", "leisure", "healthcare"]


## [code]null[/code], wenn die Merkmale keinen Betrieb beschreiben.
static func read(tags: Dictionary, place: Vector2) -> Entry:
	for key: String in _KEYS:
		if not tags.has(key):
			continue
		var name: String = "%s=%s" % [key, tags[key]]
		var is_shop: bool = _SHOPS.has(name)
		if not is_shop and not _SIGNS.has(name):
			continue
		var entry: Entry = Entry.new()
		entry.place = place
		entry.is_shop = is_shop
		entry.trade = _SHOPS[name] if is_shop else _SIGNS[name]
		entry.title = str(tags.get("name", "")) if is_shop or name in _NAMED else ""
		var cuisine: String = str(tags.get("cuisine", "")).get_slice(";", 0)
		if tags[key] in ["restaurant", "fast_food"] and _CUISINES.has(cuisine):
			entry.trade = _CUISINES[cuisine]
		return entry
	return null
