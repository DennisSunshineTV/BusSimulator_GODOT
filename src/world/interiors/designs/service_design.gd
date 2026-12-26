class_name ServiceDesign
extends RefCounted
## Räume mit Beratung statt Waren: Bank, Modegeschäft, Friseur, Büro und Praxis.

const Look := InteriorCanvas.Look


static func furnish_bank(canvas: InteriorCanvas, layout: RoomLayout, plan: InteriorPlan, style: RoomStyle) -> void:
	const COUNTER: Vector2 = Vector2(3.4, 2.2)
	for place: Transform3D in layout.opposite_door(COUNTER):
		var front: Transform3D = place.translated_local(Vector3(0.0, 0.0, COUNTER.y * 0.5 - 0.35))
		Counters.counter(canvas, front, Vector3(COUNTER.x, 1.08, 0.7), Color(0.84, 0.84, 0.82))
		canvas.box(front, Vector3(0.0, 0.5, 0.345), Vector3(COUNTER.x, 0.1, 0.012), style.accent, Look.PAINT, 0.5, 0)
		canvas.pane(front, Vector3(-0.6, 1.4, 0.1), Vector3(1.6, 0.62, 0.012))
		Counters.till(canvas, front, Vector3(0.9, 1.08, 0.0))
		canvas.box(
			place, Vector3(0.0, 1.75, -COUNTER.y * 0.5 + 0.02), Vector3(2.8, 0.6, 0.04), style.accent, Look.PAINT, 0.4, 0
		)
		canvas.label(place, Vector3(0.0, 1.75, -COUNTER.y * 0.5 + 0.045), plan.building.sign_text(), 0.24, 2.5, Color.WHITE)
		canvas.spot(front, Vector3(0.8, 0.0, -0.75), false, true)
		canvas.spot(front, Vector3(-0.6, 0.0, -0.75), false, true)
		canvas.spot(front, Vector3(0.75, 0.0, 0.85), true)
	var titles: PackedStringArray = ["Geldautomat", "Geldautomat", "Kontoauszüge"]
	var sides: PackedInt32Array = walls_from_front(layout)
	var machines: Array[Transform3D] = layout.along_walls(Vector2(1.05, 0.75), 2.0, titles.size(), sides)
	for index: int in machines.size():
		Fittings.cash_machine(canvas, machines[index], style.accent, titles[index])
		layout.keep_free(area_before(machines[index], 1.05, 1.3))
	if not machines.is_empty():
		canvas.spot(machines[0], Vector3(0.0, 0.0, 0.85), true)
	var middle: Rect2 = Rect2(layout.extent.position.x + 0.4, 3.0, layout.extent.size.x - 0.8, layout.extent.end.y - 5.6)
	var desks: Array[Transform3D] = layout.grid(Vector2(1.9, 2.7), Vector2(3.6, 3.0), Vector2(0.0, -1.0), middle, 0.35, 2)
	for place: Transform3D in desks:
		Fittings.desk(canvas, place, style.wood, style.accent, true)
		canvas.box(place, Vector3(0.0, 0.8, -1.3), Vector3(1.9, 1.6, 0.05), Color(0.72, 0.74, 0.76), Look.CLOTH, 0.0)
		canvas.obstruct(place, Vector3(0.0, 0.8, -1.3), Vector3(1.9, 1.6, 0.08))
		canvas.spot(place, Vector3(-0.2, 0.0, -0.55), false, true, true)
	for place: Transform3D in layout.along_walls(Vector2(2.0, 1.0), 0.0, 1):
		Seating.sofa(canvas, place, 1.9, style.accent.lerp(Color(0.4, 0.4, 0.42), 0.6))
	Furnisher.add_plants(canvas, layout, 3)
	Furnisher.add_pictures(canvas, layout, 3)


static func walls_from_front(layout: RoomLayout) -> PackedInt32Array:
	var order: PackedInt32Array = layout.walls_from_back()
	order.reverse()
	return order


static func area_before(place: Transform3D, width: float, depth: float) -> Rect2:
	var middle: Vector3 = place * Vector3(0.0, 0.0, 0.4 + depth * 0.5)
	var across: Vector3 = (place.basis.x * width + place.basis.z * depth).abs()
	return Rect2(middle.x - across.x * 0.5, -middle.z - across.z * 0.5, across.x, across.z)


static func furnish_clothes(canvas: InteriorCanvas, layout: RoomLayout, plan: InteriorPlan, style: RoomStyle) -> void:
	const COUNTER: Vector2 = Vector2(1.0, 3.6)
	const CABIN: Vector2 = Vector2(1.15, 1.3)
	var side: float = 1.0 if layout.extent.end.x > -layout.extent.position.x else -1.0
	var desk: Transform3D = layout.put(
		Vector2(side * (plan.door.width() * 0.5 + 2.4), 2.6), Vector2(COUNTER.y, COUNTER.x + 1.0), Vector2(-side, 0.0)
	)
	if not RoomLayout.is_nowhere(desk):
		var front: Transform3D = desk.translated_local(Vector3(0.0, 0.0, 0.5))
		Counters.counter(canvas, front, Vector3(COUNTER.y, 0.98, 0.8), Color(0.88, 0.88, 0.86))
		canvas.box(front, Vector3(0.0, 0.5, 0.4), Vector3(COUNTER.y, 0.4, 0.012), style.accent, Look.PAINT, 0.4, 0)
		for x: float in [-0.9, 0.9] as Array[float]:
			Counters.till(canvas, front, Vector3(x, 0.98, 0.0))
		canvas.spot(front, Vector3(0.8, 0.0, -0.8), false, true)
		canvas.spot(front, Vector3(0.8, 0.0, 0.9), true)
	else:
		BoothDesign.add_spare_till(canvas, layout, style)
	if layout.extent.end.y > 9.0:
		for place: Transform3D in layout.along_walls(CABIN, 0.0, 5, PackedInt32Array([layout.back_wall()])):
			Fittings.cabin(canvas, place, Vector3(CABIN.x, 2.1, CABIN.y), style.accent * 0.8)
			layout.keep_free(area_before(place, CABIN.x, 1.6))
	var tall: float = minf(2.3, plan.height - 0.3)
	for place: Transform3D in layout.along_walls(Vector2(1.5, 0.55), 2.0):
		Fittings.clothes_wall(canvas, place, Vector3(1.5, tall, 0.55))
	# Unter hoch liegenden Fenstern nur Schuhe und eine Stange.
	const LOW: float = 1.45
	for place: Transform3D in layout.along_walls(Vector2(1.5, 0.55), LOW):
		Fittings.clothes_wall(canvas, place, Vector3(1.5, LOW, 0.55))
	var is_sporty: bool = plan.building.trade in ["Sport", "Outdoor"]
	var middle: Rect2 = layout.extent.grow(-1.9)
	middle.position.y = maxf(middle.position.y, 3.4)
	middle.size.y = layout.extent.end.y - 1.9 - middle.position.y
	var stands: Array[Transform3D] = layout.grid(Vector2(1.5, 0.6), Vector2(3.0, 1.9), Vector2(0.0, -1.0), middle, 0.9, 60)
	for index: int in stands.size():
		if is_sporty and index % 3 == 1:
			Shelving.gondola(
				canvas, stands[index], Vector3(1.5, 1.45, 0.6), 4, Assortment.Topic.SPORT, Assortment.Topic.SHOES
			)
		elif plan.building.trade == "Schuhe" and index % 4 != 2:
			Shelving.gondola(
				canvas, stands[index], Vector3(1.5, 1.4, 0.6), 5, Assortment.Topic.SHOES, Assortment.Topic.SHOES
			)
		elif index % 5 == 2:
			_folded_table(canvas, stands[index], style)
		else:
			Fittings.clothes_stand(canvas, stands[index], 1.4)
		if index % 9 == 4:
			canvas.spot(stands[index], Vector3(0.2, 0.0, 0.85), true)
	for x: float in [-1.0, 1.0] as Array[float]:
		var figure: Transform3D = layout.put(
			Vector2(x * (plan.door.width() * 0.5 + 0.8), 1.0), Vector2(0.5, 0.5), Vector2(0.0, -1.0)
		)
		if not RoomLayout.is_nowhere(figure):
			Fittings.mannequin(canvas, figure)


static func _folded_table(canvas: InteriorCanvas, at: Transform3D, style: RoomStyle) -> void:
	Seating.table(canvas, at, Vector3(1.4, 0.8, 0.8), style.wood)
	for column: int in 4:
		for row: int in 2:
			var color: Color = canvas.pick(Assortment.fabric())
			for piece: int in canvas.random.randi_range(2, 6):
				var spot: Vector3 = Vector3((column - 1.5) * 0.33, 0.8 + piece * 0.042, (row - 0.5) * 0.37)
				canvas.goods.add(
					Goods.Form.BOX, at * Transform3D(Basis(Vector3.UP, canvas.random.randf_range(-0.05, 0.05)), spot),
					Vector3(0.28, 0.04, 0.32), color * canvas.random.randf_range(0.92, 1.06), color, 0.5
				)


static func furnish_salon(canvas: InteriorCanvas, layout: RoomLayout, plan: InteriorPlan, style: RoomStyle) -> void:
	add_reception(canvas, layout, plan, style)
	var stations: Array[Transform3D] = layout.along_walls(Vector2(1.5, 1.6), 2.0, 5)
	for index: int in stations.size():
		Fittings.hair_station(canvas, stations[index], style.accent)
		if index % 2 == 0:
			canvas.spot(stations[index], Vector3(0.0, 0.0, 0.2), true, false, true)
			canvas.spot(stations[index], Vector3(0.1, 0.0, 0.95), true, true)
	_add_waiting(canvas, layout, style, 3)
	Furnisher.add_plants(canvas, layout, 2)


static func furnish_office(canvas: InteriorCanvas, layout: RoomLayout, plan: InteriorPlan, style: RoomStyle) -> void:
	add_reception(canvas, layout, plan, style)
	if plan.building.sign_text().contains("Musikschule"):
		for place: Transform3D in layout.along_walls(Vector2(1.6, 1.4), 0.0, 1):
			_piano(canvas, place)
	_add_waiting(canvas, layout, style, 5)
	var tall: float = minf(2.0, plan.height - 0.3)
	for place: Transform3D in layout.along_walls(Vector2(1.0, 0.4), 2.0, 4):
		Fittings.files(canvas, place, Vector3(1.0, tall, 0.4), style.wood)
	var middle: Rect2 = Rect2(layout.extent.position.x + 0.5, 3.4, layout.extent.size.x - 1.0, layout.extent.end.y - 5.6)
	for place: Transform3D in layout.grid(Vector2(1.7, 2.6), Vector2(3.2, 3.0), Vector2(0.0, -1.0), middle, 0.3, 2):
		Fittings.desk(canvas, place, style.wood, style.accent, true)
		canvas.spot(place, Vector3(-0.2, 0.0, -0.55), false, true, true)
	Furnisher.add_plants(canvas, layout, 3)
	Furnisher.add_pictures(canvas, layout, 5)


static func add_reception(canvas: InteriorCanvas, layout: RoomLayout, plan: InteriorPlan, style: RoomStyle) -> void:
	const DESK: Vector2 = Vector2(2.4, 1.9)
	for place: Transform3D in layout.opposite_door(DESK):
		var front: Transform3D = place.translated_local(Vector3(0.0, 0.0, DESK.y * 0.5 - 0.35))
		Counters.counter(canvas, front, Vector3(DESK.x, 1.08, 0.65), style.wood, Look.WOOD)
		Counters.till(canvas, front, Vector3(0.5, 1.08, 0.0))
		canvas.box(place, Vector3(0.0, 1.8, -DESK.y * 0.5 + 0.0), Vector3(2.2, 0.42, 0.04), style.accent, Look.PAINT, 0.4, 0)
		canvas.label(place, Vector3(0.0, 1.8, -DESK.y * 0.5 + 0.025), plan.building.sign_text(), 0.17, 2.0, Color.WHITE)
		canvas.spot(front, Vector3(0.4, 0.0, -0.7), false, true)
		if canvas.random.randf() < 0.6:
			canvas.spot(front, Vector3(0.3, 0.0, 0.85), true)


static func _add_waiting(canvas: InteriorCanvas, layout: RoomLayout, style: RoomStyle, most: int) -> void:
	for place: Transform3D in layout.along_walls(Vector2(0.62, 0.75), 0.0, most):
		Seating.stacking_chair(canvas, place, style.accent)
		canvas.obstruct(place, Vector3(0.0, 0.3, 0.0), Vector3(0.5, 0.6, 0.5))
		if canvas.random.randf() < 0.35:
			canvas.spot(place, Vector3(0.0, 0.0, 0.2), false, false, true)


static func _piano(canvas: InteriorCanvas, at: Transform3D) -> void:
	const BLACK: Color = Color(0.05, 0.045, 0.045)
	canvas.box(at, Vector3(0.0, 0.6, -0.45), Vector3(1.5, 1.2, 0.36), BLACK, Look.PAINT, 0.95)
	canvas.box(at, Vector3(0.0, 0.66, -0.16), Vector3(1.5, 0.12, 0.3), BLACK, Look.PAINT, 0.95, 0)
	canvas.box(at, Vector3(0.0, 0.725, -0.12), Vector3(1.3, 0.014, 0.16), Color(0.92, 0.92, 0.88), Look.PAINT, 0.8, 0)
	for key: int in 36:
		if key % 7 not in [2, 6]:
			canvas.box(at, Vector3(-0.63 + key * 0.036, 0.738, -0.15), Vector3(0.016, 0.016, 0.1), BLACK, Look.PAINT, 0.8)
	canvas.box(at, Vector3(0.0, 0.47, 0.35), Vector3(0.7, 0.08, 0.34), BLACK, Look.CLOTH, 0.0, 0)
	for side: float in [-0.3, 0.3] as Array[float]:
		canvas.box(at, Vector3(side, 0.22, 0.35), Vector3(0.05, 0.44, 0.3), BLACK)
	canvas.obstruct(at, Vector3(0.0, 0.6, -0.3), Vector3(1.5, 1.2, 0.66))
