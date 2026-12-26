class_name Furnisher
extends RefCounted
## Richtet einen Raum nach der Art des Geschäfts ein.

## Geschäfte, die in winzigen Räumen zur Bude mit Theke werden.
const _WITH_COUNTER: Array[InteriorPlan.Kind] = [
	InteriorPlan.Kind.MARKET, InteriorPlan.Kind.RETAIL, InteriorPlan.Kind.BAKERY, InteriorPlan.Kind.GASTRO,
	InteriorPlan.Kind.CLOTHES,
]


static func furnish(canvas: InteriorCanvas, plan: InteriorPlan, style: RoomStyle) -> void:
	var layout: RoomLayout = RoomLayout.new(plan)
	if plan.kind in _WITH_COUNTER and BoothDesign.fits(plan):
		BoothDesign.furnish(canvas, layout, plan, style)
		_add_door_mat(canvas, plan)
		return
	match plan.kind:
		InteriorPlan.Kind.MARKET:
			MarketDesign.furnish(canvas, layout, plan, style)
		InteriorPlan.Kind.BAKERY:
			ShopDesign.furnish_bakery(canvas, layout, plan, style)
		InteriorPlan.Kind.CLOTHES:
			ServiceDesign.furnish_clothes(canvas, layout, plan, style)
		InteriorPlan.Kind.BANK:
			ServiceDesign.furnish_bank(canvas, layout, plan, style)
		InteriorPlan.Kind.SALON:
			ServiceDesign.furnish_salon(canvas, layout, plan, style)
		InteriorPlan.Kind.OFFICE:
			ServiceDesign.furnish_office(canvas, layout, plan, style)
		InteriorPlan.Kind.GASTRO:
			GatheringDesign.furnish_gastro(canvas, layout, plan, style)
		InteriorPlan.Kind.WORKSHOP:
			GatheringDesign.furnish_workshop(canvas, layout, plan, style)
		InteriorPlan.Kind.HALL:
			GatheringDesign.furnish_hall(canvas, layout, plan, style)
		InteriorPlan.Kind.SHOWROOM:
			ShowroomDesign.furnish(canvas, layout, plan, style)
		InteriorPlan.Kind.GYM:
			GatheringDesign.furnish_gym(canvas, layout, plan, style)
		_:
			ShopDesign.furnish_retail(canvas, layout, plan, style)
	_add_door_mat(canvas, plan)


static func add_plants(canvas: InteriorCanvas, layout: RoomLayout, most: int) -> void:
	for place: Transform3D in layout.along_walls(Vector2(0.5, 0.5), 0.0, most):
		Seating.plant(canvas, place, canvas.random.randf_range(1.0, 1.7))


## Bilder hängen über den Möbeln und belegen keinen Boden.
static func add_pictures(canvas: InteriorCanvas, layout: RoomLayout, most: int) -> void:
	var hung: int = 0
	for place: Transform3D in layout.along_walls(Vector2(1.5, 0.06), 1.9, most * 2):
		if hung < most:
			hung += 1
			Seating.picture(
				canvas, place.translated_local(Vector3(0.0, 0.0, -0.055)),
				Vector2(canvas.random.randf_range(0.5, 1.0), canvas.random.randf_range(0.4, 0.62))
			)


static func _add_door_mat(canvas: InteriorCanvas, plan: InteriorPlan) -> void:
	var width: float = minf(plan.door.width(), 3.0)
	canvas.box(
		Transform3D.IDENTITY, Vector3(
			0.0, 0.006, -InteriorPlan.WALL - 0.75
		), Vector3(width, 0.012, 1.3), Color(0.13, 0.13, 0.14),
		InteriorCanvas.Look.CLOTH, 0.0
	)
