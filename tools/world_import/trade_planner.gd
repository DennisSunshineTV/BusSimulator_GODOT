class_name TradePlanner
extends RefCounted
## Ordnet Läden, Praxen und Betriebe aus der Karte ihren Gebäuden zu. Teilen sich mehrere ein großes
## Gebäude, bekommt jeder seinen eigenen Teil davon, siehe [TenantSplitter].

const _HALL: String = "Kulturhalle"
const _HOSTS: Array[WorldTypes.BuildingKind] = [
	WorldTypes.BuildingKind.HOUSE, WorldTypes.BuildingKind.APARTMENTS,
	WorldTypes.BuildingKind.INDUSTRIAL, WorldTypes.BuildingKind.PUBLIC, WorldTypes.BuildingKind.FARM,
]
## Ohne Hausnummer hält der Import kleine Ladengebäude für Scheunen, Garagen oder Schuppen.
const _MISTAKEN: Array[WorldTypes.BuildingKind] = [
	WorldTypes.BuildingKind.FARM, WorldTypes.BuildingKind.GARAGE, WorldTypes.BuildingKind.SHED,
]
## Zu solchen Märkten gehört ein einzelner Bäcker oder Imbiss im Vorraum.
const _MARKETS: PackedStringArray = ["Supermarkt", "Getränkemarkt", "Baumarkt", "Gartencenter"]
const _MARKET_GUESTS: PackedStringArray = ["Bäckerei", "Café", "Imbiss", "Metzgerei"]

var count: int = 0
## Einträge, für die es in der Nähe keinen Platz gab.
var homeless: PackedStringArray = []

var _houses: BuildingCollector
var _entries: Array[TradeCatalog.Entry] = []
## Einträge je Gebäudenummer.
var _groups: Dictionary[int, Array] = {}


func _init(houses: BuildingCollector) -> void:
	_houses = houses


## Muss vor allem laufen, was Gebäude nach ihrer Nummer oder ihren Wänden kennt.
func plan(extract: OsmExtract, areas: Array[OsmExtract.Area], bounds: Rect2) -> void:
	for area: OsmExtract.Area in areas:
		if not area.tag("building").is_empty() or not area.tag("shop").is_empty():
			_read(area.tags, _place_in(area.outer), bounds, not area.tag("building").is_empty())
	for id: int in extract.node_tags:
		_read(extract.node_tags[id], extract.positions[id], bounds, false)
	_group()
	var splitter: TenantSplitter = TenantSplitter.new(_houses)
	for number: int in _groups:
		var entries: Array[TradeCatalog.Entry] = []
		entries.assign(_groups[number])
		_settle(number, _unique(entries), splitter)
	_houses.index_walls()
	for building: BuildingData in _houses.buildings:
		if building.trade.is_empty() and building.name.contains(_HALL):
			building.trade = _HALL
			building.brand = building.name
		count += int(not building.trade.is_empty()) + int(not building.annex.is_empty())


func _read(tags: Dictionary, place: Vector2, bounds: Rect2, is_building: bool) -> void:
	var entry: TradeCatalog.Entry = TradeCatalog.read(tags, place)
	if entry != null and bounds.has_point(place):
		entry.is_building = is_building
		_entries.append(entry)


## Mitte des Umrisses; liegt sie bei winkligen Gebäuden im Hof, die Mitte des größten Teilstücks.
static func _place_in(outline: PackedVector2Array) -> Vector2:
	var result: Vector2 = RoadCorridors.bounds_of(outline).get_center()
	if Polygons.contains(outline, result):
		return result
	var triangles: PackedInt32Array = Polygons.triangulate(outline)
	var largest: float = 0.0
	for index: int in range(0, triangles.size(), 3):
		var a: Vector2 = outline[triangles[index]]
		var b: Vector2 = outline[triangles[index + 1]]
		var c: Vector2 = outline[triangles[index + 2]]
		if absf((b - a).cross(c - a)) > largest:
			largest = absf((b - a).cross(c - a))
			result = (a + b + c) / 3.0
	return result


## Erst die Einträge in Gebäuden, dann die daneben: Sie bekommen das nächste freie Haus, sonst ziehen
## sie beim nächsten Nachbarn mit ein.
func _group() -> void:
	const REACH: float = 16.0
	## Bei Tankstellen liegt der Eintrag oft unter dem Dach über den Zapfsäulen.
	const REACH_OF_PUMPS: float = 32.0
	var beside: Array[TradeCatalog.Entry] = []
	for entry: TradeCatalog.Entry in _entries:
		var number: int = _houses.at(entry.place)
		if number >= 0 and (_houses.buildings[number].kind in _HOSTS or _houses.buildings[number].kind in _MISTAKEN):
			_join(number, entry)
		else:
			beside.append(entry)
	for entry: TradeCatalog.Entry in beside:
		var reach: float = REACH_OF_PUMPS if entry.trade == "Tankstelle" else REACH
		var number: int = _nearest(entry.place, reach, true)
		if number < 0:
			number = _nearest(entry.place, reach, false)
		if number < 0:
			homeless.append(_name_of(entry))
		else:
			_join(number, entry)


func _join(number: int, entry: TradeCatalog.Entry) -> void:
	if not _groups.has(number):
		_groups[number] = []
	_groups[number].append(entry)


func _nearest(place: Vector2, reach: float, must_be_free: bool) -> int:
	var best: float = reach
	var result: int = -1
	for edge: int in _houses.walls.near(place, reach):
		var number: int = _houses.walls.owners[edge]
		if _houses.buildings[number].kind not in _HOSTS or must_be_free and _groups.has(number):
			continue
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
			place, _houses.walls.starts[edge], _houses.walls.ends[edge]
		)
		if closest.distance_to(place) < best:
			best = closest.distance_to(place)
			result = number
	return result


## Doppelte Einträge zusammengefasst, Läden vor Praxen.
static func _unique(entries: Array[TradeCatalog.Entry]) -> Array[TradeCatalog.Entry]:
	var shops: Array[TradeCatalog.Entry] = []
	var others: Array[TradeCatalog.Entry] = []
	for entry: TradeCatalog.Entry in entries:
		var known: TradeCatalog.Entry = null
		for other: TradeCatalog.Entry in shops + others:
			if other.is_same_as(entry):
				known = other
		if known == null:
			(shops if entry.is_shop else others).append(entry)
			continue
		if known.title.is_empty():
			known.title = entry.title
		if known.is_building:
			# Der Punkt in der Karte liegt genauer als die Mitte des Gebäudes.
			known.place = entry.place
			known.is_building = entry.is_building
	return shops + others


func _settle(number: int, tenants: Array[TradeCatalog.Entry], splitter: TenantSplitter) -> void:
	var building: BuildingData = _houses.buildings[number]
	if building.kind in _MISTAKEN:
		# Das große Gewächshaus einer Gärtnerei bleibt eine Halle.
		var is_hall: bool = (
			building.kind == WorldTypes.BuildingKind.SHED and Polygons.area(building.footprint) > 300.0
		)
		building.kind = WorldTypes.BuildingKind.INDUSTRIAL if is_hall else WorldTypes.BuildingKind.HOUSE
	if tenants.size() == 2 and tenants[1].trade in _MARKETS and tenants[0].trade in _MARKET_GUESTS:
		tenants.reverse()
	var has_guest: bool = (
		tenants.size() == 2 and tenants[0].trade in _MARKETS and tenants[1].trade in _MARKET_GUESTS
	)
	var parts: Array[BuildingData] = []
	if tenants.size() > 1 and not has_guest:
		parts = splitter.split(number, tenants)
	var waiting: Array[TradeCatalog.Entry] = tenants.slice(parts.size())
	if parts.is_empty():
		open(building, waiting.pop_front() as TradeCatalog.Entry)
		parts = [building]
	for entry: TradeCatalog.Entry in waiting:
		if not _add_annex(parts, entry):
			homeless.append(_name_of(entry))


static func open(host: BuildingData, entry: TradeCatalog.Entry) -> void:
	# Öffentliche Gebäude behalten ihre Fenster.
	host.has_shop = entry.is_shop and host.kind != WorldTypes.BuildingKind.PUBLIC
	host.trade = entry.trade
	host.brand = entry.title


## Theke im Laden eines anderen.
static func _add_annex(parts: Array[BuildingData], entry: TradeCatalog.Entry) -> bool:
	for part: BuildingData in parts:
		if entry.is_shop and part.annex.is_empty():
			part.annex = entry.trade
			part.annex_brand = entry.title
			return true
	return false


static func _name_of(entry: TradeCatalog.Entry) -> String:
	return entry.trade if entry.title.is_empty() else entry.title
