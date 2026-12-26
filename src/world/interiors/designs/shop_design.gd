class_name ShopDesign
extends RefCounted
## Kleine Läden: Bäckerei, Metzgerei, Apotheke, Lotto, Teeladen und andere Fachgeschäfte.

const _Topic := Assortment.Topic
const _TOPICS: Dictionary[String, Array] = {
	"Apotheke": [_Topic.MEDICINE, _Topic.COSMETIC], "Teeladen": [_Topic.TEA], "Imkerei": [_Topic.HONEY],
	"Schreibwaren": [_Topic.BOOKS, _Topic.SWEETS, _Topic.CIGARETTES], "Kiosk": [
		_Topic.SWEETS, _Topic.CIGARETTES, _Topic.DRINKS
	],
	"Elektro": [_Topic.ELECTRIC], "Schlüsseldienst": [_Topic.TOOLS], "Buchhandlung": [_Topic.BOOKS],
	"Tankstelle": [_Topic.SWEETS, _Topic.DRINKS, _Topic.TOOLS, _Topic.CIGARETTES],
	"Optik": [_Topic.GADGETS, _Topic.COSMETIC], "Hörgeräte": [_Topic.GADGETS],
	"Blumen": [_Topic.GARDEN], "Weinhandel": [_Topic.SPIRITS], "Weingut": [_Topic.SPIRITS],
	"Lebensmittel": [_Topic.GROCERY, _Topic.DRINKS, _Topic.SWEETS], "Hofladen": [_Topic.GROCERY, _Topic.HONEY],
	"Feinkost": [_Topic.GROCERY, _Topic.SPIRITS, _Topic.HONEY], "Süßwaren": [_Topic.SWEETS],
	"Kaffeeladen": [_Topic.TEA, _Topic.WARES], "Tabakwaren": [_Topic.CIGARETTES, _Topic.BOOKS, _Topic.SWEETS],
	"Taschen": [_Topic.BAGS], "Schmuck": [_Topic.GADGETS], "Geschenke": [_Topic.WARES, _Topic.TOYS],
	"Schneiderei": [_Topic.FOLDED], "Partybedarf": [_Topic.TOYS, _Topic.WARES], "Angelbedarf": [
		_Topic.SPORT, _Topic.TOOLS
	],
	"Sanitätshaus": [_Topic.MEDICINE, _Topic.SHOES], "Computer": [_Topic.ELECTRIC, _Topic.GADGETS],
	"Mobilfunk": [_Topic.GADGETS], "Foto": [_Topic.GADGETS, _Topic.BOOKS], "Haushaltswaren": [_Topic.WARES],
	"Eisenwaren": [_Topic.TOOLS], "Werkzeug": [_Topic.TOOLS], "Schweißtechnik": [_Topic.TOOLS],
	"Autoteile": [_Topic.TOOLS, _Topic.PAINT], "Farben": [_Topic.PAINT, _Topic.TOOLS],
	"Wohnmobile": [_Topic.SPORT, _Topic.WARES, _Topic.TOOLS],
}
const _OTHER: Array[Assortment.Topic] = [_Topic.HOUSEHOLD, _Topic.BOOKS, _Topic.ELECTRIC]


static func topics_of(trade: String) -> Array[Assortment.Topic]:
	var result: Array[Assortment.Topic] = []
	result.assign(_TOPICS.get(trade, _OTHER) as Array)
	return result


static func furnish_retail(canvas: InteriorCanvas, layout: RoomLayout, plan: InteriorPlan, style: RoomStyle) -> void:
	const COUNTER: Vector2 = Vector2(2.6, 2.5)
	const RACK: Vector2 = Vector2(1.0, 0.42)
	var topics: Array[Assortment.Topic] = topics_of(plan.building.trade)
	var is_clean: bool = plan.building.trade in [
		"Apotheke", "Optik", "Elektro", "Tankstelle", "Mobilfunk", "Computer", "Hörgeräte", "Sanitätshaus", "Foto",
		"Werkzeug", "Eisenwaren", "Farben", "Autoteile", "Schweißtechnik",
	]
	var color: Color = Color(0.86, 0.86, 0.84) if is_clean else style.wood
	var look: InteriorCanvas.Look = InteriorCanvas.Look.PAINT if is_clean else InteriorCanvas.Look.WOOD
	var tall: float = minf(2.1, plan.height - 0.3)
	for place: Transform3D in layout.opposite_door(COUNTER):
		var behind: Transform3D = place.translated_local(Vector3(0.0, 0.0, -COUNTER.y * 0.5 + RACK.y * 0.5))
		Shelving.rack(
			canvas, behind, Vector3(COUNTER.x, tall, RACK.y), 6, topics[topics.size() - 1], color, color * 1.05, look
		)
		var front: Transform3D = place.translated_local(Vector3(0.0, 0.0, COUNTER.y * 0.5 - 0.35))
		Counters.counter(canvas, front, Vector3(COUNTER.x - 0.5, 1.0, 0.65), style.accent if is_clean else color, look)
		Counters.till(canvas, front, Vector3(0.45, 1.0, 0.0))
		canvas.spot(front, Vector3(0.4, 0.0, -0.75), false, true)
		if canvas.random.randf() < 0.7:
			canvas.spot(front, Vector3(0.2, 0.0, 0.8), true)
		_name_wall(canvas, behind, plan, style, tall)
	var index: int = 0
	for place: Transform3D in layout.along_walls(RACK, 2.0):
		var topic: Assortment.Topic = topics[floori(index / 3.0) % topics.size()]
		Shelving.rack(canvas, place, Vector3(RACK.x, tall, RACK.y), 5, topic, color, color * 1.05, look)
		index += 1
	var middle: Rect2 = layout.extent.grow(-1.6)
	middle.position.y = maxf(middle.position.y, 2.4)
	middle.size.y = layout.extent.end.y - 3.2 - middle.position.y
	if middle.size.y < 0.9:
		return
	var stands: Array[Transform3D] = layout.grid(Vector2(1.2, 0.8), Vector2(2.7, 2.2), Vector2(0.0, -1.0), middle, 0.85, 8)
	for stand: int in stands.size():
		var topic: Assortment.Topic = topics[stand % topics.size()]
		Shelving.gondola(canvas, stands[stand], Vector3(1.2, 1.25, 0.8), 3, topic, topic, color)
		if stand % 4 == 1:
			canvas.spot(stands[stand], Vector3(0.1, 0.0, 0.9), true)
	Furnisher.add_plants(canvas, layout, 2)


## Name des Geschäfts über dem Regal hinter der Theke.
static func _name_wall(
	canvas: InteriorCanvas, at: Transform3D, plan: InteriorPlan, style: RoomStyle, above: float
) -> void:
	var y: float = above + 0.18
	canvas.box(at, Vector3(0.0, y, 0.0), Vector3(2.2, 0.3, 0.05), style.accent, InteriorCanvas.Look.PAINT, 0.4, 0)
	canvas.label(at, Vector3(0.0, y, 0.03), plan.building.sign_text(), 0.15, 2.0, Color(0.95, 0.94, 0.9))


static func furnish_bakery(canvas: InteriorCanvas, layout: RoomLayout, plan: InteriorPlan, style: RoomStyle) -> void:
	var has_meat: bool = plan.building.trade == "Metzgerei"
	var back: int = layout.back_wall()
	var length: float = plan.wall_from(back).distance_to(plan.wall_to(back))
	var width: float = clampf(length - 2.4, 2.6, 6.4)
	for place: Transform3D in layout.opposite_door(Vector2(width, 2.6)):
		bakery_counter(canvas, place, width, style.wood, has_meat)
	if has_meat:
		for place: Transform3D in layout.along_walls(Vector2(1.5, 0.75), 2.0, 2):
			Shelving.cooler(canvas, place, Vector3(1.5, minf(2.05, plan.height - 0.3), 0.75), _Topic.CHILLED)
	else:
		var tables: Rect2 = Rect2(layout.extent.position.x + 0.5, 0.7, layout.extent.size.x - 1.0, layout.extent.end.y - 4.4)
		for place: Transform3D in layout.grid(Vector2(1.7, 1.7), Vector2(2.3, 2.2), Vector2(0.0, 1.0), tables, 0.1, 6):
			cafe_table(canvas, place, style)
	Furnisher.add_plants(canvas, layout, 2)
	Furnisher.add_pictures(canvas, layout, 4)


## Theke mit Auslage vorn, Brotwand hinten und Platz für die Bedienung dazwischen; Tiefe 2,5 m.
static func bakery_counter(canvas: InteriorCanvas, at: Transform3D, width: float, wood: Color, has_meat: bool) -> void:
	const PRICES: PackedStringArray = [
		"Brötchen  0,42", "Roggenbrot  4,60", "Dinkelbrot  4,90", "Croissant  1,70", "Streuselkuchen  2,40", "Kaffee  2,50",
	]
	const MEAT: PackedStringArray = [
		"Hackfleisch  9,90", "Schnitzel  12,90", "Bratwurst  1,60", "Leberkäse  1,50", "Schinken  2,20", "Rouladen  17,90",
	]
	var till_width: float = 0.9
	var front: Transform3D = at.translated_local(Vector3(-till_width * 0.5, 0.0, 0.83))
	Counters.vitrine(canvas, front, width - till_width, wood, has_meat)
	var desk: Transform3D = at.translated_local(Vector3((width - till_width) * 0.5, 0.0, 0.83))
	Counters.counter(canvas, desk, Vector3(till_width, 1.0, 0.8), wood, InteriorCanvas.Look.WOOD)
	Counters.till(canvas, desk, Vector3(0.05, 1.0, -0.05))
	var back: Transform3D = at.translated_local(Vector3(0.0, 0.0, -1.0))
	if has_meat:
		Counters.counter(canvas, back, Vector3(width, 0.9, 0.5), Color(0.85, 0.85, 0.83))
	else:
		Counters.bread_wall(canvas, back.translated_local(Vector3(-0.35, 0.0, 0.0)), width - 0.7, wood)
		Counters.counter(
			canvas, back.translated_local(Vector3(width * 0.5 - 0.33, 0.0, 0.0)), Vector3(0.62, 0.92, 0.45), wood,
			InteriorCanvas.Look.WOOD
		)
		Counters.coffee_machine(canvas, back, Vector3(width * 0.5 - 0.33, 0.92, 0.0))
	Counters.board(
		canvas, back, Vector3(width * 0.5 - 0.55, 1.92, -0.16), Vector2(0.95, 0.62), MEAT if has_meat else PRICES,
		Color(0.12, 0.13, 0.12), Color(0.94, 0.92, 0.84)
	)
	canvas.spot(at, Vector3((width - till_width) * 0.5, 0.0, 0.05), false, true)
	if width > 4.0:
		canvas.spot(at, Vector3(-width * 0.2, 0.0, 0.05), false, true)
	canvas.spot(at, Vector3((width - till_width) * 0.5 - 0.1, 0.0, 1.7), true)
	canvas.spot(at, Vector3((width - till_width) * 0.5 - 0.5, 0.0, 2.6), true)


## Runder Tisch mit drei Stühlen.
static func cafe_table(canvas: InteriorCanvas, at: Transform3D, style: RoomStyle) -> void:
	Seating.round_table(canvas, at, 0.36, 0.74, style.wood)
	for seat: int in 3:
		var turn: float = TAU * seat / 3.0 + canvas.random.randf_range(-0.2, 0.2)
		var place: Transform3D = at * Transform3D(
			Basis(Vector3.UP, turn), Vector3.ZERO
		).translated_local(Vector3(0.0, 0.0, -0.62))
		Seating.chair(canvas, place, style.wood * 0.85, style.accent)
		if canvas.random.randf() < 0.3:
			canvas.spot(place, Vector3(0.0, 0.0, 0.2), false, false, true)
			canvas.turned(
				at * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO), Vector3(0.0, 0.742, -0.2),
				[Vector2(0.04, 0.08), Vector2(0.025, 0.0)], Color(0.92, 0.91, 0.88), InteriorCanvas.Look.PAINT, 0.7
			)
