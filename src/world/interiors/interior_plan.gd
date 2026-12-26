class_name InteriorPlan
extends RefCounted
## Grundriss eines begehbaren Geschäfts, abgeleitet aus dem Gebäude, das von außen zu sehen ist.
##
## Der Raum rechnet in eigenen Koordinaten: Ursprung in der Mitte der Ladentür auf dem Fußboden,
## x nach rechts (von außen gesehen), y nach oben, z nach draußen. Grundrisse stehen als
## (x, Tiefe), Tiefe zählt in den Raum hinein.

enum Kind { MARKET, RETAIL, BAKERY, CLOTHES, BANK, GASTRO, SALON, OFFICE, WORKSHOP, HALL }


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
	"Bäckerei": Kind.BAKERY, "Metzgerei": Kind.BAKERY, "Mode": Kind.CLOTHES, "Schuhe": Kind.CLOTHES,
	"Bank": Kind.BANK, "Postfiliale": Kind.BANK, "Friseur": Kind.SALON, "Kosmetik": Kind.SALON,
	"Café": Kind.GASTRO, "Eiscafé": Kind.GASTRO, "Imbiss": Kind.GASTRO, "Restaurant": Kind.GASTRO,
	"Gaststätte": Kind.GASTRO, "Bar": Kind.GASTRO, "Pizzeria": Kind.GASTRO, "Ristorante": Kind.GASTRO,
	"Taverne": Kind.GASTRO, "Gasthaus": Kind.GASTRO, "Kebap-Haus": Kind.GASTRO,
	"Asia-Restaurant": Kind.GASTRO, "Hotel": Kind.GASTRO, "Pension": Kind.GASTRO,
	"Kulturhalle": Kind.HALL, "Kulturscheune": Kind.HALL, "Bürgerhaus": Kind.HALL,
	"Versicherung": Kind.OFFICE, "Reisebüro": Kind.OFFICE, "Arztpraxis": Kind.OFFICE,
	"Zahnarztpraxis": Kind.OFFICE, "Praxisklinik": Kind.OFFICE, "Tierarztpraxis": Kind.OFFICE,
	"Rathaus": Kind.OFFICE, "Fahrschule": Kind.OFFICE, "Praxis": Kind.OFFICE,
	"Steuerberatung": Kind.OFFICE, "Rechtsanwälte": Kind.OFFICE, "Immobilien": Kind.OFFICE,
	"Schule": Kind.OFFICE, "Kindertagesstätte": Kind.OFFICE,
	"KFZ-Werkstatt": Kind.WORKSHOP, "Reifenservice": Kind.WORKSHOP, "Gase": Kind.WORKSHOP,
	"Autohaus": Kind.WORKSHOP, "Autowäsche": Kind.WORKSHOP, "Feuerwehr": Kind.WORKSHOP,
	"Schreinerei": Kind.WORKSHOP, "Stuckateur": Kind.WORKSHOP, "Gartenbau": Kind.WORKSHOP,
	"Elektrotechnik": Kind.WORKSHOP, "Sanitär": Kind.WORKSHOP, "Malerbetrieb": Kind.WORKSHOP,
	"Dachdecker": Kind.WORKSHOP, "Messebau": Kind.WORKSHOP,
}
## Größte Breite und Tiefe sowie gewünschte Höhe je Art; Häuser sind niedriger.
const _SIZES: Dictionary[Kind, Vector3] = {
	Kind.MARKET: Vector3(60.0, 46.0, 3.9), Kind.RETAIL: Vector3(15.0, 9.5, 3.0),
	Kind.BAKERY: Vector3(17.0, 8.5, 3.0), Kind.CLOTHES: Vector3(40.0, 34.0, 3.6),
	Kind.BANK: Vector3(15.0, 11.0, 3.0), Kind.GASTRO: Vector3(13.0, 11.0, 3.0),
	Kind.SALON: Vector3(12.0, 9.0, 3.0), Kind.OFFICE: Vector3(12.0, 9.0, 3.0),
	Kind.WORKSHOP: Vector3(20.0, 16.0, 4.4), Kind.HALL: Vector3(34.0, 34.0, 6.0),
}

var building: BuildingData
var kind: Kind
var seed_value: int
## Lage des Raums in der Welt.
var frame: Transform3D
## Umriss der Innenwände.
var room: PackedVector2Array
var height: float
var door: Gap
var gaps: Array[Gap] = []
## Höhe des Bodens vor der Tür gegenüber dem Fußboden.
var threshold: float = 0.0
## Bei engen Straßen führen die Stufen seitlich hinab; dann ist das Podest nur so tief.
var steps_go_sideways: bool = false
var landing_depth: float = 1.0


static func is_enterable(source: BuildingData) -> bool:
	return not source.trade.is_empty() and source.kind != WorldTypes.BuildingKind.CHURCH


static func kind_of(trade: String) -> Kind:
	return _KINDS.get(trade, Kind.RETAIL)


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
	plan.room = plan._cut_room(source.footprint, size)
	if plan.room.is_empty():
		return null
	plan.height = _height_of(model, entrance.origin.y, size.z)
	plan._collect_gaps(model, entrance)
	var before: Vector3 = plan.frame * Vector3(0.0, 0.0, 1.3)
	plan.threshold = model.ground_at(Vector2(before.x, before.z)) - entrance.origin.y
	var needed: float = 1.0 + 0.3 * (ceilf(maxf(-plan.threshold, 0.0) / 0.17) - 1.0)
	var free: float = model.room_before(plan.frame.origin, out, needed)
	plan.steps_go_sideways = free < needed
	plan.landing_depth = clampf(free, BuildingDetailMesher.LEAST_SHOP_LANDING, 1.0)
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


func _cut_room(footprint: PackedVector2Array, size: Vector3) -> PackedVector2Array:
	var outline: PackedVector2Array = []
	for corner: Vector2 in footprint:
		outline.append(to_plan(corner))
	var box: PackedVector2Array = [
		Vector2(-size.x * 0.5, -2.0), Vector2(size.x * 0.5, -2.0), Vector2(size.x * 0.5, size.y),
		Vector2(-size.x * 0.5, size.y),
	]
	var inside: Vector2 = Vector2(0.0, WALL + 0.6)
	for shell: PackedVector2Array in Polygons.offset(outline, -WALL):
		for piece: PackedVector2Array in Polygons.intersect(shell, box):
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
