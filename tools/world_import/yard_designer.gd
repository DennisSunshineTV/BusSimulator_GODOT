class_name YardDesigner
extends RefCounted
## Richtet befestigte Flächen ein: Stellplätze, Lagergut, Zäune, Laternen und Bäume.

const _FENCE_GAP: float = 1.5
## Grundfläche je [enum YardData.Goods], Breite und Tiefe.
const GOODS_SIZE: Dictionary[YardData.Goods, Vector2] = {
	YardData.Goods.BLOCKS: Vector2(9.8, 2.3), YardData.Goods.PAVERS: Vector2(9.8, 2.3),
	YardData.Goods.CONTAINER: Vector2(6.1, 2.5), YardData.Goods.SKIP: Vector2(3.6, 1.9),
	YardData.Goods.BALES: Vector2(4.4, 2.6), YardData.Goods.PALLETS: Vector2(2.7, 1.4),
}

## Laternen: Ort und Blickrichtung.
var lamps: Array[Vector4] = []
var trees: PackedVector2Array = []

var _planner: YardPlanner
var _site: YardSite
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(planner: YardPlanner) -> void:
	_planner = planner


func design_all() -> void:
	for source: YardSiteFinder.Site in _planner.sites:
		for site: YardSite in YardSite.split(_planner, source):
			_design(site)


func _design(site: YardSite) -> void:
	const GOODS: Dictionary[WorldTypes.YardKind, Array] = {
		WorldTypes.YardKind.WORKS: [YardData.Goods.PALLETS, YardData.Goods.SKIP, YardData.Goods.CONTAINER],
		WorldTypes.YardKind.LOGISTICS: [YardData.Goods.CONTAINER, YardData.Goods.PALLETS],
		WorldTypes.YardKind.BUSINESS: [YardData.Goods.SKIP, YardData.Goods.PALLETS, YardData.Goods.CONTAINER],
		WorldTypes.YardKind.FARM: [YardData.Goods.BALES, YardData.Goods.BALES, YardData.Goods.PALLETS],
	}
	_site = site
	_random.seed = site.pieces[0].variation
	var bays: BayPlanner = BayPlanner.new(site)
	match site.pieces[0].kind:
		WorldTypes.YardKind.PARKING:
			bays.fill_parking()
			_light_edges(500.0)
		WorldTypes.YardKind.WORKS:
			bays.add_customer_bays()
			bays.add_staff_bays()
			_add_storage()
			_add_sundries(GOODS[WorldTypes.YardKind.WORKS], 0.4)
			_add_fences()
			_light_edges(2500.0)
		WorldTypes.YardKind.LOGISTICS:
			bays.add_customer_bays()
			bays.add_staff_bays()
			_add_sundries(GOODS[WorldTypes.YardKind.LOGISTICS], 0.3)
			_add_fences()
			_light_edges(1200.0)
		WorldTypes.YardKind.BUSINESS:
			bays.add_customer_bays()
			bays.add_staff_bays()
			_add_sundries(GOODS[WorldTypes.YardKind.BUSINESS], 0.35)
			if _random.randf() < 0.6:
				_add_fences()
			_light_edges(1200.0)
		WorldTypes.YardKind.FARM:
			_add_sundries(GOODS[WorldTypes.YardKind.FARM], 0.4)
		WorldTypes.YardKind.SPORTS:
			if site.pieces[0].surface == WorldTypes.Surface.CLAY:
				_add_fences()
		_:
			_plant_edges()
	trees.append_array(bays.trees)


## Lagerplatz eines Baustoffwerks: doppelte Reihen gestapelter Steine mit Fahrgassen.
func _add_storage() -> void:
	const PITCH: Vector2 = Vector2(11.6, 2.9)
	const BUILDING_GAP: float = 6.0
	const SHARE: float = 0.74
	for row: int in floori(_site.extent.size.y / PITCH.y):
		if row % 4 > 1:
			continue
		var goods: YardData.Goods = YardData.Goods.BLOCKS
		for column: int in floori(_site.extent.size.x / PITCH.x):
			if column % 4 == 0:
				goods = YardData.Goods.BLOCKS if _random.randf() < 0.7 else YardData.Goods.PAVERS
			var from: Vector2 = _site.extent.position + Vector2(column, row) * PITCH
			var is_used: bool = _random.randf() < SHARE
			if not is_used or _site.is_near_building(_site.corners(from, from + PITCH), BUILDING_GAP):
				continue
			if _site.is_free(_site.corners(from, from + PITCH, -1.0)):
				_add_goods(goods, _site.to_world(from + PITCH * 0.5), _site.axis.angle())


func _add_goods(goods: YardData.Goods, place: Vector2, turn: float) -> void:
	var piece: YardData = _site.piece_at(place)
	piece.goods.append(Vector3(place.x, place.y, turn))
	piece.goods_kinds.append(goods)


## Mulden, Container, Paletten oder Ballen am Rand des Hofs.
func _add_sundries(choices: Array, chance: float) -> void:
	const MARGIN: float = 0.3
	const EDGE_GAP: float = 0.7
	for rim: YardSite.Rim in _site.rims:
		if rim.kind != YardData.Edge.FREE:
			continue
		var along: Vector2 = rim.along()
		var at: float = _random.randf_range(1.0, 9.0)
		while at < rim.length() - 2.0:
			var goods: YardData.Goods = choices[_random.randi() % choices.size()]
			var size: Vector2 = GOODS_SIZE[goods]
			var place: Vector2 = (
				rim.from + along * (at + size.x * 0.5) - rim.out * (size.y * 0.5 + EDGE_GAP)
			)
			if at + size.x < rim.length() - 0.5 and _random.randf() < chance:
				var half: Vector2 = along * (size.x * 0.5 + MARGIN)
				var side: Vector2 = rim.out * (size.y * 0.5 + MARGIN)
				var outline: PackedVector2Array = [
					place - half - side, place + half - side, place + half + side, place - half + side
				]
				if _site.is_free(outline):
					_site.take(outline)
					_add_goods(goods, place, along.angle())
			at += size.x + _random.randf_range(2.0, 16.0)


func _add_fences() -> void:
	for piece: YardData in _site.pieces:
		_fence(piece)


## Zaun entlang der freien Kanten, unterbrochen an Straßen, Gebäuden und Nachbarhöfen.
func _fence(piece: YardData) -> void:
	var count: int = piece.edges.size()
	# Beginnt hinter einer nicht freien Kante, damit kein Lauf zerteilt wird.
	var first: int = 0
	while first < count and piece.edges[first] == YardData.Edge.FREE:
		first += 1
	var line: PackedVector2Array = []
	for step: int in count + 1:
		var edge: int = (first + step) % count
		var before: Vector2 = piece.outward((edge - 1 + count) % count)
		if step == count or piece.edges[edge] != YardData.Edge.FREE:
			if not line.is_empty():
				line.append(piece.outline[edge] + before * _FENCE_GAP)
				_add_clear_parts(piece, line)
			line = []
			continue
		var normal: Vector2 = piece.outward(edge)
		if not line.is_empty():
			normal = (normal + before) / maxf(1.0 + normal.dot(before), 0.4)
		line.append(piece.outline[edge] + normal * _FENCE_GAP)


func _add_clear_parts(piece: YardData, line: PackedVector2Array) -> void:
	const STEP: float = 1.1
	var part: PackedVector2Array = []
	for index: int in range(1, line.size()):
		var steps: int = maxi(1, ceili(line[index - 1].distance_to(line[index]) / STEP))
		for step: int in steps:
			var here: Vector2 = line[index - 1].lerp(line[index], step / float(steps))
			var next: Vector2 = line[index - 1].lerp(line[index], (step + 1) / float(steps))
			var is_open: bool = _site.is_open_ground((here + next) * 0.5)
			if is_open and not _site.is_beside_road(here) and not _site.is_beside_road(next):
				if part.is_empty() or step == 0:
					part.append(here)
				if index == line.size() - 1 and step == steps - 1:
					part.append(next)
			elif not part.is_empty():
				part.append(here)
				_finish_fence(piece, part)
				part = []
	_finish_fence(piece, part)


static func _finish_fence(piece: YardData, part: PackedVector2Array) -> void:
	const SHORTEST: float = 4.0
	var length: float = 0.0
	for index: int in range(1, part.size()):
		length += part[index - 1].distance_to(part[index])
	if length > SHORTEST:
		piece.fences.append(part)


func _light_edges(least_area: float) -> void:
	if _site.area < least_area:
		return
	for place: Vector4 in _along_edges(32.0, 1.15):
		lamps.append(place)


## Bäume rund um Schulen, Kirchen und Plätze, mit Abstand zu den Hauswänden.
func _plant_edges() -> void:
	const WALL_GAP: float = 4.0
	for place: Vector4 in _along_edges(13.0, 1.8):
		var at: Vector2 = Vector2(place.x, place.y)
		var is_clear: bool = _random.randf() < 0.6
		for turn: int in 6:
			is_clear = is_clear and not _planner.houses.has(at + Vector2.from_angle(turn * TAU / 6.0) * WALL_GAP)
		if is_clear:
			trees.append(at)


## Freie Stellen neben den Kanten in gleichmäßigem Abstand: Ort und Richtung zur Fläche.
func _along_edges(spacing: float, setback: float) -> Array[Vector4]:
	var result: Array[Vector4] = []
	var next: float = spacing * 0.4
	for rim: YardSite.Rim in _site.rims:
		if rim.kind != YardData.Edge.FREE:
			continue
		while next < rim.length():
			var place: Vector2 = rim.from + rim.along() * next + rim.out * setback
			if _site.is_open_ground(place):
				result.append(Vector4(place.x, place.y, -rim.out.x, -rim.out.y))
			next += spacing
		next -= rim.length()
	return result
