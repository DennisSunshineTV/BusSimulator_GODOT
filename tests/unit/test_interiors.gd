extends TestCase
## Prüft die begehbaren Räume aller Geschäfte: Eingang, Größe, Einrichtung und freie Wege.

## Jeder Anteil des Testlaufs prüft andere Läden.
const SPLITS_ITSELF: bool = true
const _CELL: float = 0.2

static var _world: WorldData = load(WorldData.PATH)
static var _index: WorldIndex = WorldIndex.create(_world)
static var _drafts: Array[Interior.Draft] = []
static var _closed: PackedStringArray = []


static func _all() -> Array[Interior.Draft]:
	if _drafts.is_empty():
		var shops: Array[BuildingData] = own_share(_world.buildings.filter(InteriorPlan.is_enterable))
		var rooms: Array[Interior.Draft] = []
		rooms.resize(shops.size())
		var build: Callable = func(number: int) -> void:
			rooms[number] = Interior.draft(shops[number], _world, _index)
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(build, shops.size()))
		for number: int in shops.size():
			if rooms[number] == null:
				_closed.append(shops[number].sign_text())
			else:
				_drafts.append(rooms[number])
	return _drafts


static func _name_of(draft: Interior.Draft) -> String:
	return "%s %s" % [draft.plan.building.sign_text(), draft.plan.building.bounds.get_center().round()]


func test_every_shop_can_be_entered() -> void:
	check(_all().size() > 30, "%d Räume" % _all().size())
	check(_closed.is_empty(), "Ohne Eingang: %s" % ", ".join(_closed))
	const WANTED: Dictionary[String, InteriorPlan.Kind] = {
		"Hoefer": InteriorPlan.Kind.BAKERY, "Kulturhalle Ochtendung": InteriorPlan.Kind.HALL,
		"Lidl": InteriorPlan.Kind.MARKET, "KiK": InteriorPlan.Kind.CLOTHES,
		"Netto Marken-Discount": InteriorPlan.Kind.MARKET, "Sparkasse": InteriorPlan.Kind.BANK,
		"Volksbank": InteriorPlan.Kind.BANK, "Marien-Apotheke": InteriorPlan.Kind.RETAIL,
	}
	for title: String in WANTED:
		var found: bool = _world.buildings.any(func(building: BuildingData) -> bool:
			return (
				building.sign_text() == title and InteriorPlan.is_enterable(building)
				and InteriorPlan.create(building, _world, _index).kind == WANTED[title]
			))
		check(found, "%s ist begehbar und passend eingerichtet" % title)


func test_rooms_lie_inside_their_buildings() -> void:
	for draft: Interior.Draft in _all():
		var plan: InteriorPlan = draft.plan
		for corner: Vector2 in plan.room:
			if not Geometry2D.is_point_in_polygon(corner, plan.shell):
				check(false, "%s: Ecke %s liegt außerhalb" % [_name_of(draft), corner])
				break
		check(plan.height > 2.35, "%s: Höhe %.2f m" % [_name_of(draft), plan.height])
		check(plan.door != null and plan.door.is_door, "%s hat eine Tür" % _name_of(draft))
		check(RoomDoor.clear_width(plan) > WalkerBody.RADIUS * 2.0 + 0.2, "%s: Tür ist breit genug" % _name_of(draft))
		check(plan.gaps.size() <= 24, "%s: %d Durchbrüche" % [_name_of(draft), plan.gaps.size()])
		check(plan.room.size() <= 48, "%s: %d Ecken" % [_name_of(draft), plan.room.size()])


func test_rooms_are_furnished_within_their_walls() -> void:
	for draft: Interior.Draft in _all():
		var canvas: InteriorCanvas = draft.canvas
		var fewest: int = 3 if Polygons.area(draft.plan.room) < 15.0 else 4
		check(canvas.blocks.size() >= fewest, "%s: %d Möbel" % [_name_of(draft), canvas.blocks.size()])
		var staff: int = 0
		for spot: InteriorCanvas.Spot in canvas.spots:
			staff += 1 if spot.is_staff else 0
		if draft.plan.building.trade not in ["Feuerwehr", "Autowäsche"]:
			check(staff > 0, "%s hat Personal" % _name_of(draft))
		var outside: int = 0
		for form: Goods.Form in canvas.goods.buffers:
			var buffer: PackedFloat32Array = canvas.goods.buffers[form]
			for at: int in range(0, buffer.size(), Goods.STRIDE):
				var place: Vector2 = Vector2(buffer[at + 3], -buffer[at + 11])
				var is_high: bool = buffer[at + 7] > draft.plan.height
				outside += 1 if is_high or not Geometry2D.is_point_in_polygon(place, draft.plan.room) else 0
		check_equal(outside, 0, "%s: Waren außerhalb des Raums" % _name_of(draft))


## Vom Eingang muss der Fahrer zu jedem Platz kommen, an dem jemand vor einer Theke steht, und in
## den größten Teil des freien Raums.
func test_ways_are_free() -> void:
	for draft: Interior.Draft in _all():
		var extent: Rect2 = draft.plan.extent()
		var size: Vector2i = Vector2i((extent.size / _CELL).ceil())
		var blocked: PackedByteArray = _blocked_cells(draft, extent.position, size)
		var start: Vector2i = Vector2i(((Vector2(0.0, 0.8) - extent.position) / _CELL).floor())
		check_equal(blocked[start.y * size.x + start.x], 0, "%s: hinter der Tür ist frei" % _name_of(draft))
		var free: int = blocked.count(0)
		var reached: int = _flood(blocked, size, start)
		check(reached > free * 0.6, "%s: erreichbar %d von %d Feldern" % [_name_of(draft), reached, free])
		for spot: InteriorCanvas.Spot in draft.canvas.spots:
			if spot.is_seated or spot.is_staff:
				continue
			var cell: Vector2i = Vector2i(
				((Vector2(spot.place.origin.x, -spot.place.origin.z) - extent.position) / _CELL).floor()
			)
			var is_near: bool = false
			for y: int in range(-3, 4):
				for x: int in range(-3, 4):
					var next: Vector2i = cell + Vector2i(x, y)
					if Rect2i(Vector2i.ZERO, size).has_point(next) and blocked[next.y * size.x + next.x] == 2:
						is_near = true
			check(is_near, "%s: Platz %s ist erreichbar" % [_name_of(draft), spot.place.origin.snapped(Vector3.ONE * 0.1)])


## 1, wo der Körper des Fahrers anstößt.
static func _blocked_cells(draft: Interior.Draft, start: Vector2, size: Vector2i) -> PackedByteArray:
	var result: PackedByteArray = []
	result.resize(size.x * size.y)
	for y: int in size.y:
		for x: int in size.x:
			var place: Vector2 = start + (Vector2(x, y) + Vector2.ONE * 0.5) * _CELL
			if not Geometry2D.is_point_in_polygon(place, draft.plan.room):
				result[y * size.x + x] = 1
	for index: int in draft.canvas.blocks.size():
		var block: Transform3D = draft.canvas.blocks[index]
		var half: Vector3 = draft.canvas.block_sizes[index] * 0.5
		if block.origin.y - half.y > WalkerBody.HEIGHT or block.origin.y + half.y < 0.34:
			continue
		var reach: float = Vector2(half.x, half.z).length() + WalkerBody.RADIUS
		var center: Vector2 = Vector2(block.origin.x, -block.origin.z)
		var from: Vector2i = Vector2i(((center - Vector2.ONE * reach - start) / _CELL).floor()).max(Vector2i.ZERO)
		var to: Vector2i = Vector2i(((center + Vector2.ONE * reach - start) / _CELL).ceil()).min(size)
		var inverse: Transform3D = block.affine_inverse()
		for y: int in range(from.y, to.y):
			for x: int in range(from.x, to.x):
				var place: Vector2 = start + (Vector2(x, y) + Vector2.ONE * 0.5) * _CELL
				var local: Vector3 = inverse * Vector3(place.x, block.origin.y, -place.y)
				var beyond: Vector2 = (Vector2(local.x, local.z).abs() - Vector2(half.x, half.z)).max(Vector2.ZERO)
				if beyond.length() < WalkerBody.RADIUS:
					result[y * size.x + x] = 1
	return result


## Markiert alles Erreichbare mit 2 und zählt es.
static func _flood(cells: PackedByteArray, size: Vector2i, start: Vector2i) -> int:
	var open: Array[Vector2i] = [start]
	var count: int = 0
	cells[start.y * size.x + start.x] = 2
	while not open.is_empty():
		var cell: Vector2i = open.pop_back()
		count += 1
		for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN] as Array[Vector2i]:
			var next: Vector2i = cell + way
			if next.x < 0 or next.y < 0 or next.x >= size.x or next.y >= size.y:
				continue
			if cells[next.y * size.x + next.x] == 0:
				cells[next.y * size.x + next.x] = 2
				open.append(next)
	return count


func test_goods_have_sound_shapes() -> void:
	for form: int in Goods.Form.size():
		var title: String = Goods.Form.keys()[form]
		var bounds: AABB = Goods.mesh_of(form as Goods.Form).get_aabb()
		check_near(bounds.position.y, 0.0, 0.05, "%s steht auf dem Boden" % title)
		check_near(bounds.size.y, 1.0, 0.06, "%s ist einen Meter hoch" % title)
	for topic: int in Assortment.Topic.size():
		check(not Assortment.of(topic as Assortment.Topic).is_empty(), "%s hat Waren" % Assortment.Topic.keys()[topic])


## Zwischen Straße und Ladentür steht keine Einfriedung.
func test_fences_leave_shop_doors_free() -> void:
	for draft: Interior.Draft in _all():
		var frame: Transform3D = draft.plan.frame
		var ahead: Vector3 = frame * Vector3(0.0, 0.0, 6.0)
		var from: Vector2 = Vector2(frame.origin.x, frame.origin.z)
		for plot: Plot in _index.plots.around(WorldStreamer.tile_of(from)):
			for border: Plot.Border in plot.borders:
				var hit: Variant = Geometry2D.segment_intersects_segment(
					border.from, border.to, from, Vector2(ahead.x, ahead.z)
				)
				check(hit == null, "%s: %s vor der Tür" % [_name_of(draft), Plot.Fence.keys()[border.kind]])
