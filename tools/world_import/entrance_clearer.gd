class_name EntranceClearer
## Räumt die Wege zu den Ladentüren auf Betriebshöfen frei: Lagergut davor verschwindet, Zäune
## bekommen dort eine Lücke. Wo eine Ladentür sitzt, steht erst fest, wenn die Welt fertig ist.

const _LENGTH: float = 7.0
## Kürzere Reststücke eines Zauns fallen weg.
const _LEAST_FENCE: float = 0.6


## Liefert die Zahl der entfernten Stücke und der unterbrochenen Zäune.
static func clear(world: WorldData) -> Vector2i:
	var index: WorldIndex = WorldIndex.create(world)
	var result: Vector2i = Vector2i.ZERO
	for building: BuildingData in world.buildings:
		if not InteriorPlan.is_enterable(building):
			continue
		var yards: Array[YardData] = _yards_around(index, building.bounds.grow(_LENGTH))
		if yards.is_empty():
			continue
		var way: PackedVector2Array = InteriorPlan.way_to(BuildingModel.create(building, world, index), _LENGTH)
		if way.is_empty():
			continue
		for yard: YardData in yards:
			result.x += _remove_goods(yard, way)
			result.y += _open_fences(yard, way)
	return result


static func _yards_around(index: WorldIndex, area: Rect2) -> Array[YardData]:
	var result: Array[YardData] = []
	var first: Vector2i = WorldStreamer.tile_of(area.position)
	var last: Vector2i = WorldStreamer.tile_of(area.end)
	for x: int in range(first.x, last.x + 1):
		for y: int in range(first.y, last.y + 1):
			for yard: YardData in WorldIndex.items(index.yards, Vector2i(x, y)):
				if yard not in result:
					result.append(yard)
	return result


static func _remove_goods(yard: YardData, way: PackedVector2Array) -> int:
	var goods: PackedVector3Array = []
	var kinds: PackedByteArray = []
	for number: int in yard.goods.size():
		var item: Vector3 = yard.goods[number]
		var half: Vector2 = YardDesigner.GOODS_SIZE[yard.goods_kinds[number] as YardData.Goods] * 0.5
		var pose: Transform2D = Transform2D(item.z, Vector2(item.x, item.y))
		var outline: PackedVector2Array = pose * PackedVector2Array([
			-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)
		])
		if Geometry2D.intersect_polygons(outline, way).is_empty():
			goods.append(item)
			kinds.append(yard.goods_kinds[number])
	var removed: int = yard.goods.size() - goods.size()
	yard.goods = goods
	yard.goods_kinds = kinds
	return removed


static func _open_fences(yard: YardData, way: PackedVector2Array) -> int:
	var opened: int = 0
	var fences: Array[PackedVector2Array] = []
	for line: PackedVector2Array in yard.fences:
		var crossing: Array[PackedVector2Array] = Geometry2D.intersect_polyline_with_polygon(line, way)
		# Bis an den Rand des Weges darf ein Zaun reichen.
		if crossing.all(func(part: PackedVector2Array) -> bool: return part[0].distance_to(part[-1]) < 0.05):
			fences.append(line)
			continue
		opened += 1
		for rest: PackedVector2Array in Geometry2D.clip_polyline_with_polygon(line, way):
			if rest[0].distance_to(rest[-1]) > _LEAST_FENCE:
				fences.append(rest)
	yard.fences = fences
	return opened
