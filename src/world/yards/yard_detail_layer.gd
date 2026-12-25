class_name YardDetailLayer
extends TileLayer
## Zäune und Lagergut auf Betriebshöfen, nur in der Nähe.

const _FENCE_HEIGHT: float = 1.85
## Ballfang um Tennisplätze.
const _COURT_FENCE_HEIGHT: float = 3.2
## Halbe Größe des Hindernisses je [enum YardData.Goods].
const _OBSTACLES: Dictionary[YardData.Goods, Vector3] = {
	YardData.Goods.BLOCKS: Vector3(4.85, 1.0, 1.1), YardData.Goods.PAVERS: Vector3(4.85, 0.8, 1.1),
	YardData.Goods.CONTAINER: Vector3(3.03, 1.3, 1.22), YardData.Goods.SKIP: Vector3(1.6, 0.65, 0.85),
	YardData.Goods.BALES: Vector3(2.0, 1.4, 1.25), YardData.Goods.PALLETS: Vector3(1.3, 0.7, 0.42),
}

var _world: WorldData
var _index: WorldIndex
var _materials: WorldMaterials


func _init(
	world: WorldData, index: WorldIndex, materials: WorldMaterials, p_radius: float
) -> void:
	_world = world
	_index = index
	_materials = materials
	radius = p_radius
	priority_factor = 1.12


func build(tile: Vector2i) -> Variant:
	var yards: Array = WorldIndex.items(_index.yards, tile)
	if yards.is_empty():
		return null
	var area: Rect2 = WorldStreamer.tile_rect(tile)
	var canvas: PlotCanvas = PlotCanvas.new(Vector3(area.position.x, 0.0, area.position.y))
	var goods: PartBatches = PartBatches.new()
	var fences: FenceMesher = FenceMesher.new(canvas, _index.ground_level(tile))
	for yard: YardData in yards:
		for border: Plot.Border in _borders_in(yard, area):
			fences.add_border(border)
			if yard.kind == WorldTypes.YardKind.SPORTS and border.from.distance_to(border.to) > 6.0:
				_add_windscreen(canvas, border, tile)
		var places: Array[Transform3D] = _goods_in(yard, tile)
		for number: int in places.size():
			if area.has_point(Vector2(yard.goods[number].x, yard.goods[number].y)):
				places[number].origin -= canvas.origin
				goods.place(
					YardKit.part(yard.goods_kinds[number] as YardData.Goods, hash([yard.variation, number])),
					places[number], Color.WHITE
				)
	var batches: Array[PartSorter.Batch] = PartSorter.collect(
		_materials.plot_kit().atlas, canvas.parts.buffers
	)
	batches.append_array(PartSorter.collect(_materials.yard_kit().atlas, goods.buffers))
	var mesh: TileMesh = canvas.to_mesh(_materials)
	if mesh.is_empty() and batches.is_empty():
		return null
	return [mesh, batches]


func instantiate(data: Variant) -> Node3D:
	var content: Array = data
	var node: Node3D = (content[0] as TileMesh).instantiate()
	PartSorter.add_nodes(node, content[1] as Array[PartSorter.Batch])
	return node


## Grüne Windschutzplane am Zaun eines Tennisplatzes, zwischen den Pfosten leicht bewegt.
func _add_windscreen(canvas: PlotCanvas, border: Plot.Border, tile: Vector2i) -> void:
	const LOW: float = 0.12
	const HIGH: float = 2.0
	const GREEN: Color = Color(0.06, 0.2, 0.12)
	var ground: GroundLevel = _index.ground_level(tile)
	var side: Vector2 = (border.to - border.from).orthogonal().normalized()
	var steps: int = maxi(2, roundi(border.from.distance_to(border.to) / 1.1))
	for step: int in steps:
		var ends: PackedVector3Array = []
		var lows: PackedVector3Array = []
		for end: int in 2:
			var place: Vector2 = border.from.lerp(border.to, (step + end) / float(steps))
			var sway: float = 0.045 + 0.03 * sin((step + end) * 2.1)
			ends.append(border.foot(place + side * sway, ground) - canvas.origin)
			lows.append(ends[end] + Vector3.UP * (LOW - border.drop(place, ground)))
		var shade: Color = GREEN * (0.92 + 0.12 * sin(step * 1.7))
		canvas.paint.add_quad(
			ends[0] + Vector3.UP * HIGH, ends[1] + Vector3.UP * HIGH, lows[1], lows[0], Rect2(0, 0, 1, 1),
			shade
		)


## Zaunstrecken, deren Mitte in der Kachel liegt. Um Sportplätze stehen sie in deren Ebene, auch
## wo das Gelände daneben schon abfällt.
func _borders_in(yard: YardData, area: Rect2) -> Array[Plot.Border]:
	var result: Array[Plot.Border] = []
	var is_court: bool = yard.kind == WorldTypes.YardKind.SPORTS
	var plane: Plane = Plane()
	if is_court and not yard.fences.is_empty():
		var corners: PackedVector3Array = []
		for corner: Vector2 in yard.outline:
			corners.append(Vector3(corner.x, _world.height_at(corner), corner.y))
		plane = Polygons.plane_of(corners)
	for line: PackedVector2Array in yard.fences:
		for index: int in range(1, line.size()):
			if not area.has_point((line[index - 1] + line[index]) * 0.5):
				continue
			var border: Plot.Border = Plot.Border.new()
			border.from = line[index - 1]
			border.to = line[index]
			border.kind = Plot.Fence.MESH
			border.height = _COURT_FENCE_HEIGHT if is_court else _FENCE_HEIGHT
			border.plane = plane
			border.look = absi(yard.variation)
			result.append(border)
	return result


## Standorte des Lagerguts in Weltkoordinaten, der Neigung des Hofs folgend.
func _goods_in(yard: YardData, tile: Vector2i) -> Array[Transform3D]:
	const REACH: float = 1.0
	var result: Array[Transform3D] = []
	if yard.goods.is_empty():
		return result
	var ground: GroundLevel = _index.ground_level(tile)
	for entry: Vector3 in yard.goods:
		var place: Vector2 = Vector2(entry.x, entry.y)
		var along: Vector2 = Vector2.from_angle(entry.z)
		var side: Vector2 = -along.orthogonal()
		var ahead: Vector3 = ground.deck_at(place + along * REACH) - ground.deck_at(place - along * REACH)
		var right: Vector3 = ground.deck_at(place + side * REACH) - ground.deck_at(place - side * REACH)
		var up: Vector3 = right.cross(ahead).normalized()
		result.append(Transform3D(
			Basis(ahead.normalized(), up, ahead.normalized().cross(up)), ground.deck_at(place)
		))
	return result


## Zäune und Lagergut für die Kollision, relativ zur Kachelecke.
func add_obstacles(target: SurfaceBuilder, tile: Vector2i) -> void:
	const DEPTH: float = 0.6
	var area: Rect2 = WorldStreamer.tile_rect(tile)
	var origin: Vector3 = Vector3(area.position.x, 0.0, area.position.y)
	for yard: YardData in WorldIndex.items(_index.yards, tile):
		for border: Plot.Border in _borders_in(yard, area):
			var ground: GroundLevel = _index.ground_level(tile)
			var a: Vector3 = border.foot(border.from, ground) - origin
			var b: Vector3 = border.foot(border.to, ground) - origin
			target.add_quad(
				a + Vector3.UP * border.height, b + Vector3.UP * border.height,
				b + Vector3.DOWN * (DEPTH + border.drop(border.to, ground)),
				a + Vector3.DOWN * (DEPTH + border.drop(border.from, ground)), Rect2()
			)
		var places: Array[Transform3D] = _goods_in(yard, tile)
		for number: int in places.size():
			if not area.has_point(Vector2(yard.goods[number].x, yard.goods[number].y)):
				continue
			var half: Vector3 = _OBSTACLES[yard.goods_kinds[number] as YardData.Goods]
			var place: Transform3D = places[number]
			target.add_box(
				place.origin + place.basis.y * half.y - origin, place.basis * Basis.from_scale(half)
			)
