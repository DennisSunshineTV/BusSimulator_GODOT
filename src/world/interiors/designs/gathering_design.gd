class_name GatheringDesign
extends RefCounted
## Gaststätten, Säle und Werkstätten.

const Look := InteriorCanvas.Look


static func furnish_gastro(canvas: InteriorCanvas, layout: RoomLayout, plan: InteriorPlan, style: RoomStyle) -> void:
	var back: int = layout.back_wall()
	var width: float = clampf(plan.wall_from(back).distance_to(plan.wall_to(back)) - 1.6, 2.4, 5.0)
	for place: Transform3D in layout.opposite_door(Vector2(width, 2.9)):
		_add_bar(canvas, place, width, plan, style)
	var is_ice: bool = plan.building.trade in ["Eiscafé", "Café"]
	var cloth: Color = style.accent.lerp(Color(0.85, 0.82, 0.76), 0.25)
	var tables: Rect2 = Rect2(layout.extent.position.x + 0.3, 0.5, layout.extent.size.x - 0.6, layout.extent.end.y - 3.9)
	var pitch: Vector2 = Vector2(2.3, 2.2) if is_ice else Vector2(2.35, 2.75)
	for place: Transform3D in layout.grid(Vector2(1.5, 1.9), pitch, Vector2(0.0, 1.0), tables, 0.1, 14):
		if is_ice:
			ShopDesign.cafe_table(canvas, place, style)
		else:
			Seating.dining_set(canvas, place, 4, style.wood, cloth, 2 if canvas.random.randf() < 0.5 else 0)
		Seating.pendant(canvas, place, plan.height, minf(1.75, plan.height - 0.75), style.accent)
	Furnisher.add_plants(canvas, layout, 2)
	Furnisher.add_pictures(canvas, layout, 6)


static func _add_bar(
	canvas: InteriorCanvas, at: Transform3D, width: float, plan: InteriorPlan, style: RoomStyle
) -> void:
	var back: Transform3D = at.translated_local(Vector3(0.0, 0.0, -1.24))
	Shelving.rack(
		canvas, back, Vector3(width, minf(2.1, plan.height - 0.25), 0.36), 5, Assortment.Topic.SPIRITS, style.wood * 0.75,
		style.wood * 0.8, Look.WOOD
	)
	var front: Transform3D = at.translated_local(Vector3(0.0, 0.0, 0.35))
	Counters.counter(canvas, front, Vector3(width, 1.1, 0.65), style.wood * 0.8, Look.WOOD, style.wood * 0.6)
	# Zapfsäule mit drei Hähnen.
	canvas.tube(front, Vector3(-0.2, 1.1, -0.05), Vector3(-0.2, 1.5, -0.05), 0.045, Color(0.78, 0.62, 0.3))
	canvas.box(front, Vector3(-0.2, 1.52, -0.05), Vector3(0.5, 0.09, 0.09), Color(0.78, 0.62, 0.3), Look.METAL, 0.8, 0)
	for tap: int in 3:
		canvas.tube(
			front, Vector3(-0.36 + tap * 0.16, 1.5, 0.0), Vector3(-0.36 + tap * 0.16, 1.4, 0.05), 0.012,
			Color(0.78, 0.62, 0.3)
		)
		canvas.tube(
			front, Vector3(-0.36 + tap * 0.16, 1.55, -0.05), Vector3(-0.36 + tap * 0.16, 1.67, 0.0), 0.014,
			Color(0.1, 0.1, 0.1)
		)
	Counters.till(canvas, front, Vector3(width * 0.5 - 0.4, 1.1, 0.0))
	Counters.coffee_machine(canvas, front, Vector3(-width * 0.5 + 0.4, 1.1, -0.05))
	var stools: int = floori((width - 0.5) / 0.7)
	for stool: int in stools:
		var x: float = (stool - (stools - 1) * 0.5) * 0.7
		Seating.stool(canvas, front.translated_local(Vector3(x, 0.0, 0.62)), 0.76, style.accent)
		canvas.obstruct(front, Vector3(x, 0.4, 0.62), Vector3(0.34, 0.8, 0.34))
	canvas.box(
		back, Vector3(0.0, 2.24, 0.1), Vector3(minf(width, 2.6), 0.28, 0.04), style.accent * 0.8, Look.PAINT, 0.3, 0
	)
	canvas.label(
		back, Vector3(0.0, 2.24, 0.125), plan.building.sign_text(), 0.14, minf(width, 2.4), Color(0.95, 0.9, 0.76)
	)
	canvas.spot(front, Vector3(0.3, 0.0, -0.8), false, true)
	canvas.spot(front, Vector3(0.1, 0.0, 1.15), true)


static func furnish_workshop(canvas: InteriorCanvas, layout: RoomLayout, plan: InteriorPlan, style: RoomStyle) -> void:
	const BENCH: Vector2 = Vector2(2.4, 0.8)
	var trade: String = plan.building.trade
	var middle: Rect2 = Rect2(layout.extent.position.x + 0.8, 3.2, layout.extent.size.x - 1.6, layout.extent.end.y - 4.4)
	match trade:
		"Feuerwehr":
			for place: Transform3D in layout.grid(
				Vector2(2.6, 7.2), Vector2(4.4, 8.0), Vector2(0.0, -1.0),
				Rect2(middle.position - Vector2(0.0, 0.8), middle.size + Vector2(0.0, 0.8)), 0.7, 2
			):
				WorkGear.fire_engine(canvas, place, clampf((plan.height - 0.12) / 2.9, 0.8, 1.0))
			for place: Transform3D in layout.along_walls(Vector2(2.7, 0.55), 2.0, 5):
				WorkGear.lockers(canvas, place, 6)
		"Autowäsche":
			var has_car: bool = false
			for place: Transform3D in layout.grid(
				Vector2(3.6, 1.0), Vector2(5.0, 3.0), Vector2(0.0, -1.0),
				Rect2(middle.position.x, 1.8, middle.size.x, middle.end.y - 1.8), 0.2, 4
			):
				for side: float in [-1.0, 1.0] as Array[float]:
					WorkGear.wash_brush(canvas, place.translated_local(Vector3(side * 1.45, 0.0, 0.0)), style.accent)
				var depth: float = -place.origin.z
				var is_before_door: bool = absf(place.origin.x) < plan.door.width() * 0.5 + 1.6
				if has_car or is_before_door or depth < 2.4 or depth > layout.extent.end.y - 2.3:
					continue
				has_car = true
				var look: int = canvas.random.randi() & 0xFFFF
				WorkGear.car(canvas, place, look, CarLibrary.paint_of(look))
				canvas.obstruct(place, Vector3(0.0, 0.7, 0.0), Vector3(1.8, 1.4, 4.1))
		"KFZ-Werkstatt", "Reifenservice", "Prüfstelle":
			for place: Transform3D in layout.grid(Vector2(3.6, 4.6), Vector2(4.6, 5.6), Vector2(0.0, -1.0), middle, 0.35, 3):
				var raise: float = 1.65 if plan.height > 3.6 and canvas.random.randf() < 0.6 else 0.12
				if plan.height > 2.75:
					WorkGear.car_lift(canvas, place, style.accent, raise)
				else:
					var look: int = canvas.random.randi() & 0xFFFF
					WorkGear.car(canvas, place, look, CarLibrary.paint_of(look))
					canvas.obstruct(place, Vector3(0.0, 0.7, 0.0), Vector3(1.8, 1.4, 4.1))
				canvas.spot(place, Vector3(0.4, 0.0, 2.75), true, true)
			for place: Transform3D in layout.along_walls(Vector2(0.75, 0.75), 0.0, 5):
				WorkGear.tyres(canvas, place, canvas.random.randi_range(3, 6))
		"Gartenbau":
			for place: Transform3D in layout.grid(Vector2(1.6, 0.9), Vector2(2.6, 2.2), Vector2(0.0, -1.0), middle, 0.7, 8):
				Shelving.gondola(canvas, place, Vector3(1.6, 1.1, 0.9), 2, Assortment.Topic.GARDEN, Assortment.Topic.GARDEN)
			Furnisher.add_plants(canvas, layout, 8)
		_:
			for place: Transform3D in layout.grid(Vector2(2.4, 1.2), Vector2(4.4, 3.4), Vector2(0.0, -1.0), middle, 0.9, 6):
				Seating.table(canvas, place, Vector3(2.4, 0.9, 1.2), Color(0.6, 0.45, 0.28))
				Shelving.fill(canvas, place, Vector3(-1.0, 0.9, 0.2), 1.3, 0.4, 0.3, Assortment.Topic.TOOLS)
			for place: Transform3D in layout.along_walls(Vector2(1.3, 0.9), 0.0, 3):
				Shelving.pallet(canvas, place, Assortment.Topic.TOOLS)
	var benches: Array[Transform3D] = layout.along_walls(BENCH, 2.0, 4)
	for index: int in benches.size():
		WorkGear.workbench(canvas, benches[index], BENCH.x, style.accent)
		if index == 0:
			canvas.spot(benches[index], Vector3(-0.3, 0.0, 0.75), true, true)
	for place: Transform3D in layout.along_walls(Vector2(1.33, 0.5), 2.0, 8):
		Shelving.rack(canvas, place, Vector3(1.33, 2.0, 0.5), 4, Assortment.Topic.TOOLS, Color(0.45, 0.5, 0.56))


static func furnish_gym(canvas: InteriorCanvas, layout: RoomLayout, plan: InteriorPlan, style: RoomStyle) -> void:
	ServiceDesign.add_reception(canvas, layout, plan, style)
	for place: Transform3D in layout.along_walls(Vector2(1.6, 0.08), 0.0, 6):
		Fittings.mirror(canvas, place.translated_local(Vector3(0.0, 0.0, -0.03)), Vector2(1.5, 1.7))
	for place: Transform3D in layout.along_walls(Vector2(2.7, 0.55), 2.0, 2):
		WorkGear.lockers(canvas, place, 6)
	var middle: Rect2 = Rect2(layout.extent.position.x + 0.8, 2.8, layout.extent.size.x - 1.6, layout.extent.end.y - 4.0)
	var places: Array[Transform3D] = layout.grid(
		Vector2(1.6, 1.9), Vector2(2.4, 2.9), Vector2(0.0, -1.0), middle, 0.35, 24
	)
	for index: int in places.size():
		var at: Transform3D = places[index]
		match (floori(-at.origin.z / 2.9) + floori(index / 5.0)) % 3:
			0:
				SportGear.treadmill(canvas, at, style.accent)
			1:
				SportGear.weight_bench(canvas, at, style.accent)
			_:
				SportGear.cable_tower(canvas, at, style.accent)
		if index % 5 == 2:
			canvas.spot(at, Vector3(0.3, 0.0, 1.2), true)
	Furnisher.add_plants(canvas, layout, 2)


static func furnish_hall(canvas: InteriorCanvas, layout: RoomLayout, plan: InteriorPlan, style: RoomStyle) -> void:
	const FACING: Vector2 = Vector2(0.0, -1.0)
	var curtain: Color = Color(0.42, 0.05, 0.07)
	var back: int = layout.back_wall()
	var length: float = plan.wall_from(back).distance_to(plan.wall_to(back))
	var is_large: bool = layout.extent.end.y > 18.0
	var size: Vector3 = Vector3(
		minf(length - 0.4, 14.0 if is_large else 6.0), 0.9 if is_large else 0.4, 6.0 if is_large else 2.6
	)
	var front: float = layout.extent.end.y
	for place: Transform3D in layout.opposite_door(Vector2(size.x, size.z + 1.2)):
		var podium: Transform3D = place.translated_local(Vector3(0.0, 0.0, -0.6))
		WorkGear.stage(canvas, podium, size, plan.height, curtain)
		front = -(place * Vector3(0.0, 0.0, size.z * 0.5 + 1.2)).z
	# Theke und Garderobe im vorderen Teil.
	for place: Transform3D in layout.along_walls(Vector2(4.0, 2.6), 0.0, 1, ServiceDesign.walls_from_front(layout)):
		_add_bar(canvas, place, 4.0, plan, style)
		layout.keep_free(ServiceDesign.area_before(place, 4.0, 2.2))
	for place: Transform3D in layout.along_walls(Vector2(2.4, 0.7), 2.0, 3, ServiceDesign.walls_from_front(layout)):
		Fittings.clothes_stand(canvas, place, 2.3, false)
	var first: float = 7.5 if is_large else 3.4
	var rows: Rect2 = Rect2(layout.extent.position.x + 2.0, first, layout.extent.size.x - 4.0, front - 1.2 - first)
	var aisle: float = rows.get_center().x
	for place: Transform3D in layout.grid(Vector2(0.54, 0.6), Vector2(0.56, 1.05), FACING, rows):
		if absf(place.origin.x - aisle) < 0.85:
			continue
		var seat: Transform3D = place * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		Seating.stacking_chair(canvas, seat, style.accent)
		canvas.obstruct(seat, Vector3(0.0, 0.3, 0.0), Vector3(0.5, 0.6, 0.48))
		if canvas.random.randf() < 0.03:
			canvas.spot(seat, Vector3(0.0, 0.0, 0.2), false, false, true)
	# In verwinkelten Sälen führt der Weg geradeaus von der Tür weg.
	var path: float = aisle
	for share: float in [0.25, 0.5, 0.75, 1.0] as Array[float]:
		if not layout.is_inside(Vector2(aisle * share, first), Vector2.ONE * 0.6, FACING):
			path = 0.0
	var walk: InteriorCanvas.Spot = canvas.spot(RoomLayout.at(Vector2(path, first), FACING), Vector3.ZERO)
	walk.goal = RoomShell.lift(Vector2(path, front - 1.4), 0.0)
	Furnisher.add_plants(canvas, layout, 4)
