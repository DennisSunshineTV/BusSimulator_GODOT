class_name BoothDesign
extends RefCounted
## Imbissbude, Eisdiele und Kiosk: kaum größer als ein Zimmer. Die Theke teilt den Raum quer, auf der
## einen Seite kommt die Kundschaft herein, auf der anderen steht das Personal.

const _Topic := Assortment.Topic
const Look := InteriorCanvas.Look
const _SNACKS: PackedStringArray = [
	"Currywurst  3,90", "Pommes  3,20", "Bratwurst  3,50", "Döner  6,90", "Schnitzel  9,80", "Cola  2,50",
]
const _ICE: PackedStringArray = [
	"Kugel Eis  1,60", "Spaghetti-Eis  6,50", "Eiskaffee  4,90", "Waffel  4,20", "Espresso  2,20", "Milchshake  4,50",
]
## Platz für das Personal samt Theke und Regal dahinter.
const _DEPTH: float = 2.15


static func fits(plan: InteriorPlan) -> bool:
	const LARGEST: float = 34.0
	const SHALLOW: float = 4.3
	return Polygons.area(plan.room) < LARGEST or plan.extent().size.y < SHALLOW


static func furnish(canvas: InteriorCanvas, layout: RoomLayout, plan: InteriorPlan, style: RoomStyle) -> void:
	const RACK: Vector2 = Vector2(1.0, 0.42)
	var topics: Array[Assortment.Topic] = _topics_of(plan)
	var tall: float = minf(2.0, plan.height - 0.3)
	_add_counter(canvas, layout, plan, style, topics[-1])
	for place: Transform3D in layout.along_walls(Vector2(0.9, 0.62), 2.0, 1):
		Shelving.cooler(canvas, place, Vector3(0.9, tall, 0.62), _Topic.DRINKS)
	var racks: Array[Transform3D] = layout.along_walls(RACK, 2.0, 10)
	for index: int in racks.size():
		Shelving.rack(
			canvas, racks[index], Vector3(RACK.x, tall, RACK.y), 5, topics[index % topics.size()], style.wood,
			style.wood * 1.05, Look.WOOD
		)
	Furnisher.add_plants(canvas, layout, 1)
	Furnisher.add_pictures(canvas, layout, 2)


## Die Theke reicht über die ganze Raumtiefe, so weit sie zwischen den Wänden Platz findet.
static func _add_counter(
	canvas: InteriorCanvas, layout: RoomLayout, plan: InteriorPlan, style: RoomStyle, topic: Assortment.Topic
) -> void:
	const SHORTEST: float = 1.2
	const STEP: float = 0.1
	var half_door: float = plan.door.width() * 0.5 + 0.25
	var extent: Rect2 = layout.extent
	var order: Array[float] = [1.0, -1.0]
	if extent.end.x < -extent.position.x:
		order.reverse()
	for side: float in order:
		var edge: float = extent.end.x if side > 0.0 else -extent.position.x
		var middle: float = maxf(edge - _DEPTH * 0.5 - 0.04, half_door + _DEPTH * 0.5 + 0.01)
		var width: float = extent.size.y - 0.06
		while width > SHORTEST:
			var start: float = extent.position.y + 0.03 + width * 0.5
			while start <= extent.end.y - width * 0.5:
				var place: Transform3D = layout.put(
					Vector2(side * middle, start), Vector2(width, _DEPTH), Vector2(-side, 0.0)
				)
				if not RoomLayout.is_nowhere(place):
					_build_counter(canvas, place, width, plan, style, topic)
					return
				start += STEP
			width -= STEP


static func _build_counter(
	canvas: InteriorCanvas, at: Transform3D, width: float, plan: InteriorPlan, style: RoomStyle, topic: Assortment.Topic
) -> void:
	var front: Transform3D = at.translated_local(Vector3(0.0, 0.0, _DEPTH * 0.5 - 0.35))
	var back: Transform3D = at.translated_local(Vector3(0.0, 0.0, -_DEPTH * 0.5 + 0.21))
	Counters.counter(canvas, front, Vector3(width, 1.0, 0.65), style.accent)
	Counters.till(canvas, front, Vector3(width * 0.5 - 0.5, 1.0, 0.0))
	if plan.kind in [InteriorPlan.Kind.GASTRO, InteriorPlan.Kind.BAKERY]:
		var is_ice: bool = plan.building.trade in ["Eiscafé", "Café"]
		Counters.counter(canvas, back, Vector3(width, 0.9, 0.42), Color(0.72, 0.73, 0.74), Look.METAL)
		Counters.coffee_machine(canvas, back, Vector3(-width * 0.5 + 0.4, 0.9, 0.0))
		Counters.board(
			canvas, back, Vector3(0.0, minf(1.85, plan.height - 0.55), -0.18), Vector2(minf(width - 0.2, 1.5), 0.8),
			_ICE if is_ice else _SNACKS, Color(0.12, 0.13, 0.12), Color(0.94, 0.92, 0.84)
		)
	else:
		Shelving.rack(
			canvas, back, Vector3(width, minf(2.0, plan.height - 0.3), 0.42), 5, topic, style.wood, style.wood * 1.05,
			Look.WOOD
		)
	canvas.spot(front, Vector3(width * 0.5 - 0.6, 0.0, -0.75), false, true)
	canvas.spot(front, Vector3(width * 0.5 - 0.7, 0.0, 0.8), true)


static func _topics_of(plan: InteriorPlan) -> Array[Assortment.Topic]:
	match plan.kind:
		InteriorPlan.Kind.GASTRO, InteriorPlan.Kind.BAKERY:
			return [_Topic.SWEETS, _Topic.DRINKS]
		InteriorPlan.Kind.MARKET:
			return MarketDesign.topics_of(plan.building.trade)
	return ShopDesign.topics_of(plan.building.trade)


## Kleine Kasse an irgendeiner Wand, wo ein verwinkelter Raum keinen Platz für die übliche lässt.
static func add_spare_till(canvas: InteriorCanvas, layout: RoomLayout, style: RoomStyle) -> void:
	for size: Vector2 in [Vector2(2.4, 2.0), Vector2(1.7, 1.8), Vector2(1.2, 1.7)] as Array[Vector2]:
		for place: Transform3D in layout.along_walls(size, 0.0, 1, ServiceDesign.walls_from_front(layout)):
			var front: Transform3D = place.translated_local(Vector3(0.0, 0.0, size.y * 0.5 - 0.33))
			Counters.counter(canvas, front, Vector3(size.x, 1.0, 0.62), style.accent)
			Counters.till(canvas, front, Vector3(0.2, 1.0, 0.0))
			canvas.spot(front, Vector3(0.1, 0.0, -0.75), false, true)
			canvas.spot(front, Vector3(0.0, 0.0, 0.8), true)
			layout.keep_free(ServiceDesign.area_before(place, size.x, size.y * 0.5 + 0.8))
			return
