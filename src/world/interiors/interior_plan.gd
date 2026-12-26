class_name InteriorPlan
extends RefCounted
## Grundriss eines begehbaren Geschäfts, abgeleitet aus dem Gebäude, das von außen zu sehen ist.
##
## Der Raum rechnet in eigenen Koordinaten: Ursprung in der Mitte der Ladentür auf dem Fußboden,
## x nach rechts (von außen gesehen), y nach oben, z nach draußen. Grundrisse stehen als
## (x, Tiefe), Tiefe zählt in den Raum hinein.

enum Kind { MARKET, RETAIL, BAKERY, CLOTHES, BANK, GASTRO, SALON, OFFICE, WORKSHOP, HALL, SHOWROOM, GYM }


## Durchbruch in der Außenwand: Ladentür, Schaufenster oder Fenster.
class Gap:
	extends RefCounted
	## Lage auf der Außenwand im Raum: linke und rechte Kante von außen gesehen, Unterkante, Oberkante.
	var from: Vector2
	var to: Vector2
	var low: float
	var high: float
	var is_door: bool = false
	## Wand des Raums, in der der Durchbruch liegt.
	var edge: int = -1

	func width() -> float:
		return from.distance_to(to)


## Abstand der Innenwand von der Außenfläche.
const WALL: float = 0.28
## So weit reicht vor einer tiefer liegenden Tür die Schräge hinab in den Raum.
const PIT: float = 0.75
const _MOST_GAPS: int = 24

const _KINDS: Dictionary[String, Kind] = {
	"Supermarkt": Kind.MARKET, "Getränkemarkt": Kind.MARKET, "Lebensmittel": Kind.MARKET,
	"Baumarkt": Kind.MARKET, "Landhandel": Kind.MARKET, "Großhandel": Kind.MARKET, "Drogerie": Kind.MARKET,
	"Kaufhaus": Kind.MARKET, "Sonderposten": Kind.MARKET, "Spielwaren": Kind.MARKET, "Tierbedarf": Kind.MARKET,
	"Babymarkt": Kind.MARKET, "Gartencenter": Kind.MARKET, "Baustoffe": Kind.MARKET, "Bastelbedarf": Kind.MARKET,
	"Bäckerei": Kind.BAKERY, "Metzgerei": Kind.BAKERY, "Mode": Kind.CLOTHES, "Schuhe": Kind.CLOTHES,
	"Sport": Kind.CLOTHES, "Outdoor": Kind.CLOTHES,
	"Bank": Kind.BANK, "Postfiliale": Kind.BANK, "Friseur": Kind.SALON, "Kosmetik": Kind.SALON,
	"Massage": Kind.SALON, "Tattoo": Kind.SALON, "Hundesalon": Kind.SALON,
	"Café": Kind.GASTRO, "Eiscafé": Kind.GASTRO, "Imbiss": Kind.GASTRO, "Restaurant": Kind.GASTRO,
	"Gaststätte": Kind.GASTRO, "Bar": Kind.GASTRO, "Pizzeria": Kind.GASTRO, "Ristorante": Kind.GASTRO,
	"Taverne": Kind.GASTRO, "Gasthaus": Kind.GASTRO, "Kebap-Haus": Kind.GASTRO,
	"Asia-Restaurant": Kind.GASTRO, "Hotel": Kind.GASTRO, "Pension": Kind.GASTRO, "Biergarten": Kind.GASTRO,
	"Catering": Kind.GASTRO,
	"Kulturhalle": Kind.HALL, "Kulturscheune": Kind.HALL, "Bürgerhaus": Kind.HALL,
	"Tanzschule": Kind.HALL,
	"Versicherung": Kind.OFFICE, "Reisebüro": Kind.OFFICE, "Arztpraxis": Kind.OFFICE,
	"Zahnarztpraxis": Kind.OFFICE, "Praxisklinik": Kind.OFFICE, "Tierarztpraxis": Kind.OFFICE,
	"Rathaus": Kind.OFFICE, "Fahrschule": Kind.OFFICE, "Praxis": Kind.OFFICE,
	"Steuerberatung": Kind.OFFICE, "Rechtsanwälte": Kind.OFFICE, "Immobilien": Kind.OFFICE,
	"Schule": Kind.OFFICE, "Kindertagesstätte": Kind.OFFICE,
	"Volkshochschule": Kind.OFFICE, "Verwaltung": Kind.OFFICE, "Jobcenter": Kind.OFFICE, "Hausbau": Kind.OFFICE,
	"Physiotherapie": Kind.OFFICE,
	"Möbel": Kind.SHOWROOM, "Küchen": Kind.SHOWROOM, "Betten": Kind.SHOWROOM, "Fahrräder": Kind.SHOWROOM,
	"Motorräder": Kind.SHOWROOM, "Autohaus": Kind.SHOWROOM, "Autovermietung": Kind.SHOWROOM,
	"Kaminöfen": Kind.SHOWROOM, "Badstudio": Kind.SHOWROOM, "Fliesen": Kind.SHOWROOM,
	"Bodenbeläge": Kind.SHOWROOM, "Sonnenschutz": Kind.SHOWROOM, "Museum": Kind.SHOWROOM,
	"Fitnessstudio": Kind.GYM,
	"KFZ-Werkstatt": Kind.WORKSHOP, "Reifenservice": Kind.WORKSHOP, "Gase": Kind.WORKSHOP,
	"Prüfstelle": Kind.WORKSHOP, "Autowäsche": Kind.WORKSHOP, "Feuerwehr": Kind.WORKSHOP,
	"Schreinerei": Kind.WORKSHOP, "Stuckateur": Kind.WORKSHOP, "Gartenbau": Kind.WORKSHOP,
	"Elektrotechnik": Kind.WORKSHOP, "Sanitär": Kind.WORKSHOP, "Malerbetrieb": Kind.WORKSHOP,
	"Dachdecker": Kind.WORKSHOP, "Messebau": Kind.WORKSHOP, "Heizung & Sanitär": Kind.WORKSHOP,
	"Metallbau": Kind.WORKSHOP, "Bauunternehmen": Kind.WORKSHOP, "Gebäudereinigung": Kind.WORKSHOP,
	"Zaunbau": Kind.WORKSHOP, "Lagerräume": Kind.WORKSHOP, "Werkzeugverleih": Kind.WORKSHOP,
	"Anhänger": Kind.WORKSHOP,
}
## Größte Breite und Tiefe sowie gewünschte Höhe je Art; Häuser sind niedriger.
const _SIZES: Dictionary[Kind, Vector3] = {
	Kind.MARKET: Vector3(60.0, 46.0, 3.9), Kind.RETAIL: Vector3(15.0, 9.5, 3.0),
	Kind.BAKERY: Vector3(17.0, 8.5, 3.0), Kind.CLOTHES: Vector3(40.0, 34.0, 3.6),
	Kind.BANK: Vector3(15.0, 11.0, 3.0), Kind.GASTRO: Vector3(13.0, 11.0, 3.0),
	Kind.SALON: Vector3(12.0, 9.0, 3.0), Kind.OFFICE: Vector3(12.0, 9.0, 3.0),
	Kind.WORKSHOP: Vector3(20.0, 16.0, 4.4), Kind.HALL: Vector3(34.0, 34.0, 6.0),
	Kind.SHOWROOM: Vector3(32.0, 24.0, 3.8), Kind.GYM: Vector3(24.0, 18.0, 3.6),
}

var building: BuildingData
var kind: Kind
var seed_value: int
## Lage des Raums in der Welt.
var frame: Transform3D
## Außenwände des ganzen Gebäudes.
var shell: PackedVector2Array = []
## Umriss der Innenwände.
var room: PackedVector2Array
var height: float
var door: Gap
var gaps: Array[Gap] = []
## Höhe des Bodens vor der Tür gegenüber dem Fußboden.
var threshold: float = 0.0
## Bei engen Straßen führen die Stufen seitlich hinab; dann ist das Podest nur so tief.
var steps_go_sideways: bool = false
## 1 nach rechts vom Gebäude aus gesehen, -1 nach links.
var steps_side: float = 1.0
var landing_depth: float = 1.0


static func is_enterable(source: BuildingData) -> bool:
	return not source.trade.is_empty() and source.kind != WorldTypes.BuildingKind.CHURCH


static func kind_of(trade: String) -> Kind:
	return _KINDS.get(trade, Kind.RETAIL)


## Ob Kühlregale brummen.
func has_fridges() -> bool:
	return kind == Kind.BAKERY or building.trade in ["Supermarkt", "Lebensmittel", "Getränkemarkt"]


## [code]null[/code], wenn das Gebäude keinen Eingang zu ebener Erde hat.
static func create(source: BuildingData, world: WorldData, index: WorldIndex) -> InteriorPlan:
	var model: BuildingModel = BuildingModel.create(source, world, index)
	var entrance: BuildingModel.WallPanel = entrance_of(model)
	if entrance == null:
		return null
	var plan: InteriorPlan = InteriorPlan.new()
	plan.building = source
	plan.kind = Kind.OFFICE if source.sign_text().contains("Musikschule") else kind_of(source.trade)
	plan.seed_value = absi(source.variation)
	var out: Vector3 = entrance.right.cross(entrance.up)
	plan.frame = Transform3D(
		Basis(entrance.right, Vector3.UP, out), entrance.at(entrance.size.x * 0.5, 0.0)
	)
	var size: Vector3 = _SIZES[plan.kind]
	for corner: Vector2 in model.plan.ring:
		plan.shell.append(plan.to_plan(corner))
	plan.room = plan._cut_room(size)
	if plan.room.is_empty():
		return null
	plan.height = _height_of(model, entrance.origin.y, size.z)
	plan._collect_gaps(model, entrance)
	var steps: DoorSteps = DoorSteps.before(
		model, plan.frame.origin, entrance.right, entrance.size.x * 0.5 + 0.25
	)
	plan.threshold = -steps.drop
	plan.steps_go_sideways = steps.goes_sideways
	plan.steps_side = steps.side
	plan.landing_depth = clampf(steps.room, BuildingDetailMesher.LEAST_SHOP_LANDING, 1.0)
	return plan


## Die Ladentür, sonst Haustür oder Tor; bei mehreren die nächste zum Schild. Eingänge, vor denen
## die Straße viel höher liegt, sind die letzte Wahl.
static func entrance_of(model: BuildingModel) -> BuildingModel.WallPanel:
	const LOWEST_HEAD: float = 1.9
	var result: BuildingModel.WallPanel = null
	var best: float = INF
	for panel: BuildingModel.WallPanel in model.panels:
		if panel.wall == null or panel.up.y < 0.99 or panel.size.y < LOWEST_HEAD:
			continue
		var above: float = panel.origin.y - model.floor_height
		var rank: float = 0.0
		match panel.kind:
			BuildingModel.Opening.SHOP:
				# Schaufenster haben eine Brüstung.
				if above > 0.36 or panel.size.y < 2.2:
					continue
			BuildingModel.Opening.DOOR:
				rank = 100.0
			BuildingModel.Opening.GATE:
				rank = 200.0
			_:
				continue
		if not panel.wall.is_front:
			rank += 1000.0
		var middle: Vector3 = panel.at(panel.size.x * 0.5, 0.0)
		var sign_place: Vector2 = panel.wall.point(panel.wall.length * 0.5)
		rank += Vector2(middle.x, middle.z).distance_to(sign_place)
		var before: Vector3 = panel.at(panel.size.x * 0.5, 0.0, 1.3)
		if model.ground_at(Vector2(before.x, before.z)) - panel.origin.y > 0.5:
			rank += 500.0
		if rank < best:
			best = rank
			result = panel
	return result


## Der Weg vor der Ladentür, von der Wand [param length] Meter nach außen, in Weltkoordinaten;
## leer ohne Tür.
static func way_to(model: BuildingModel, length: float) -> PackedVector2Array:
	const BESIDE: float = 0.45
	var result: PackedVector2Array = []
	var entrance: BuildingModel.WallPanel = entrance_of(model)
	if entrance != null:
		for corner: Vector2 in [
			Vector2(-BESIDE, 0.0), Vector2(entrance.size.x + BESIDE, 0.0),
			Vector2(entrance.size.x + BESIDE, length), Vector2(-BESIDE, length)
		] as Array[Vector2]:
			var place: Vector3 = entrance.at(corner.x, 0.0, corner.y)
			result.append(Vector2(place.x, place.z))
	return result


static func _height_of(model: BuildingModel, floor_level: float, wanted: float) -> float:
	var style: BuildingStyle = model.style
	var is_hall: bool = style.kind in [WorldTypes.BuildingKind.INDUSTRIAL, WorldTypes.BuildingKind.PUBLIC]
	var clear: float = style.eaves - (floor_level - model.floor_height)
	if is_hall:
		return clampf(clear - 0.35, 2.7, wanted)
	return clampf(minf(style.level_height, clear) - 0.2, 2.42, 2.75)


## Weltpunkt als (x, Tiefe).
func to_plan(place: Vector2) -> Vector2:
	var local: Vector3 = frame.affine_inverse() * Vector3(place.x, frame.origin.y, place.y)
	return Vector2(local.x, -local.z)


func _cut_room(size: Vector3) -> PackedVector2Array:
	var box: PackedVector2Array = [
		Vector2(-size.x * 0.5, -2.0), Vector2(size.x * 0.5, -2.0), Vector2(size.x * 0.5, size.y),
		Vector2(-size.x * 0.5, size.y),
	]
	var inside: Vector2 = Vector2(0.0, WALL + 0.6)
	for lining: PackedVector2Array in Polygons.offset(shell, -WALL):
		for piece: PackedVector2Array in Polygons.intersect(lining, box):
			if Geometry2D.is_point_in_polygon(inside, piece):
				return _without_slivers(piece)
	return []


static func _without_slivers(ring: PackedVector2Array) -> PackedVector2Array:
	const LEAST: float = 0.05
	var result: PackedVector2Array = []
	for index: int in ring.size():
		if ring[index].distance_to(ring[index - 1]) > LEAST:
			result.append(ring[index])
	if Polygons.is_clockwise(result):
		result.reverse()
	return result


func _collect_gaps(model: BuildingModel, entrance: BuildingModel.WallPanel) -> void:
	for panel: BuildingModel.WallPanel in model.panels:
		var is_glazed: bool = panel.kind in [BuildingModel.Opening.SHOP, BuildingModel.Opening.WINDOW]
		if panel.wall == null or panel.up.y < 0.99 or not (is_glazed or panel == entrance):
			continue
		var gap: Gap = Gap.new()
		var left: Vector3 = panel.at(0.0, 0.0)
		var right: Vector3 = panel.at(panel.size.x, 0.0)
		gap.from = to_plan(Vector2(left.x, left.z))
		gap.to = to_plan(Vector2(right.x, right.z))
		gap.low = panel.origin.y - frame.origin.y
		gap.high = gap.low + panel.size.y
		gap.is_door = panel == entrance
		gap.edge = _edge_at(gap)
		if gap.edge < 0 or gap.low < -0.4 or gap.high > height - 0.02 and not gap.is_door:
			continue
		if gap.is_door:
			gap.low = 0.0
			gap.high = minf(gap.high, height - 0.05)
			door = gap
			gaps.push_front(gap)
		else:
			gap.low = maxf(gap.low, 0.0)
			gaps.append(gap)
	gaps.sort_custom(func(a: Gap, b: Gap) -> bool: return (a.from + a.to).length() < (b.from + b.to).length())
	if gaps.size() > _MOST_GAPS:
		gaps.resize(_MOST_GAPS)


## Innenwand hinter einem Durchbruch oder −1, wenn dort ein anderer Teil des Hauses liegt.
func _edge_at(gap: Gap) -> int:
	const SLACK: float = 0.1
	for index: int in room.size():
		var a: Vector2 = room[index]
		var b: Vector2 = room[(index + 1) % room.size()]
		var along: Vector2 = (b - a).normalized()
		var from: float = (gap.from - a).dot(along)
		var to: float = (gap.to - a).dot(along)
		var beside: float = absf((gap.from - a).cross(along))
		if (
			absf(beside - WALL) < SLACK and absf(absf(from - to) - gap.width()) < 0.02
			and minf(from, to) > 0.0 and maxf(from, to) < a.distance_to(b)
		):
			return index
	return -1


func wall_from(edge: int) -> Vector2:
	return room[edge]


func wall_to(edge: int) -> Vector2:
	return room[(edge + 1) % room.size()]


## Richtung in den Raum.
func inward(edge: int) -> Vector2:
	var along: Vector2 = (wall_to(edge) - wall_from(edge)).normalized()
	var side: Vector2 = Vector2(-along.y, along.x)
	var middle: Vector2 = (wall_from(edge) + wall_to(edge)) * 0.5
	return side if Geometry2D.is_point_in_polygon(middle + side * 0.05, room) else -side


func extent() -> Rect2:
	var result: Rect2 = Rect2(room[0], Vector2.ZERO)
	for corner: Vector2 in room:
		result = result.expand(corner)
	return result


## Quader um den ganzen Raum, in seinen eigenen Koordinaten.
func enclosure() -> AABB:
	var flat: Rect2 = extent()
	return AABB(Vector3(flat.position.x, 0.0, -flat.end.y), Vector3(flat.size.x, height, flat.end.y))


func contains(place: Vector3) -> bool:
	var local: Vector3 = frame.affine_inverse() * place
	return (
		local.y > -1.0 and local.y < height + 0.5
		and Geometry2D.is_point_in_polygon(Vector2(local.x, -local.z), room)
	)
