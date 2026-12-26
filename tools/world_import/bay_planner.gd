class_name BayPlanner
extends RefCounted
## Verteilt Stellplätze und Baumscheiben auf einer befestigten Fläche. Sind Fahrgassen in der
## Karte eingetragen, liegen die Stellplätze an ihnen, sonst entsteht ein übliches Raster.

const _BAY: Vector2 = Vector2(2.5, 5.0)
const _PARALLEL_BAY: Vector2 = Vector2(5.8, 2.2)
## Schmalste Fahrgasse zwischen zwei Reihen.
const _AISLE: float = 5.4
const _WIDEST_AISLE: float = 7.5
## Nach so vielen Stellplätzen folgt auf großen Parkplätzen eine Baumscheibe.
const _BAYS_PER_TREE: int = 9
const _LEAST_TREE_AREA: float = 700.0
const _BED_WIDTH: float = 2.2

var trees: PackedVector2Array = []

var _site: YardSite
var _per_tree: int


func _init(site: YardSite) -> void:
	_site = site
	_per_tree = _BAYS_PER_TREE if site.area > _LEAST_TREE_AREA else 0


func fill_parking() -> void:
	var lanes: Array[YardSite.Rim] = _site.rims.filter(
		func(rim: YardSite.Rim) -> bool: return rim.way == YardPlanner.Way.SERVICE and rim.length() > 5.0
	)
	lanes.sort_custom(func(a: YardSite.Rim, b: YardSite.Rim) -> bool: return a.length() > b.length())
	var main: Vector2 = _site.axis
	for lane: YardSite.Rim in lanes:
		_add_along(lane, false)
	_site.turn_to(main)
	if lanes.is_empty():
		_keep_entries_open()
	if lanes.is_empty() or _site.extent.size.y > _BAY.y * 2.0 + _AISLE:
		_fill_grid()


## Vor der Mitte jeder Straßenfront bleibt Platz zum Ein- und Ausfahren.
func _keep_entries_open() -> void:
	const HALF_WIDTH: float = 3.2
	const DEPTH: float = 7.0
	if _site.extent.size.y < _BAY.y * 2.0:
		return
	for rim: YardSite.Rim in _site.rims:
		if rim.way != YardPlanner.Way.STREET or rim.length() < 2.0:
			continue
		var half: Vector2 = rim.along() * minf(HALF_WIDTH, rim.length() * 0.5)
		var middle: Vector2 = (rim.from + rim.to) * 0.5
		_site.take([
			middle - half, middle + half, middle + half - rim.out * DEPTH, middle - half - rim.out * DEPTH
		])


func _fill_grid() -> void:
	var depth: float = _site.extent.size.y
	var low: float = _site.extent.position.y
	var high: float = _site.extent.end.y
	var is_low_side: bool = _road_share(low) >= _road_share(high)
	if depth < 4.2:
		_add_row(low if is_low_side else high, 1.0 if is_low_side else -1.0, _PARALLEL_BAY, true)
	elif depth < _BAY.y * 2.0:
		var bay: Vector2 = Vector2(_BAY.x, minf(_BAY.y, depth))
		_add_row(low if is_low_side else high, 1.0 if is_low_side else -1.0, bay, false)
	elif depth < _BAY.y * 2.0 + _AISLE:
		_add_row(high - _BAY.y if is_low_side else low + _BAY.y, 1.0 if is_low_side else -1.0, _BAY, false)
	else:
		var modules: int = floori(depth / (_BAY.y * 2.0 + _AISLE))
		var aisle: float = minf(depth / modules - _BAY.y * 2.0, _WIDEST_AISLE)
		var rest: float = (depth - modules * (_BAY.y * 2.0 + aisle)) * 0.5
		for module: int in modules:
			var start: float = low + rest + module * (_BAY.y * 2.0 + aisle)
			_add_row(start + _BAY.y, -1.0, _BAY, false)
			_add_row(start + _BAY.y + aisle, 1.0, _BAY, false)


## Anteil einer Längsseite, der an einer befahrbaren Straße liegt.
func _road_share(side: float) -> float:
	var sum: float = 0.0
	for rim: YardSite.Rim in _site.rims:
		if (
			rim.way >= YardPlanner.Way.SERVICE
			and absf(((rim.from + rim.to) * 0.5).dot(_site.across) - side) < 2.0
		):
			sum += absf((rim.to - rim.from).dot(_site.axis))
	return sum / _site.extent.size.x


## Stellplätze mit der Fahrgasse jenseits der Kante oder, bei [param is_nose_out], mit der
## Motorhaube zur Kante.
func _add_along(rim: YardSite.Rim, is_nose_out: bool, longest: float = INF) -> void:
	_site.axis = rim.along()
	_site.across = rim.out
	var line: float = rim.from.dot(rim.out)
	_site.extent = Rect2(rim.from.dot(_site.axis), line, minf(rim.length(), longest), 0.0)
	if is_nose_out:
		_add_row(line - _BAY.y - 0.1, 1.0, _BAY, false)
	else:
		_add_row(line - 0.05, -1.0, _BAY, false)


## Reiht Stellplätze auf, solange sie frei und erreichbar sind. [param front] ist die Lage der
## Fahrgassenseite, [param side] zeigt von dort in die Stellplätze.
func _add_row(front: float, side: float, bay: Vector2, is_parallel: bool) -> void:
	const SEARCH_STEP: float = 0.5
	var row: BayRow = null
	var at: float = _site.extent.position.x
	while at + bay.x <= _site.extent.end.x + 0.01:
		var is_bed_due: bool = row != null and _per_tree > 0 and row.count == _per_tree
		var width: float = _BED_WIDTH if is_bed_due else bay.x
		var from: Vector2 = Vector2(at, front)
		var to: Vector2 = Vector2(at + width, front + side * bay.y)
		if (
			not _site.is_free(_site.corners(from, to, 0.06))
			or not _is_reachable(at + width * 0.5, front - side * 2.4)
		):
			_finish(row)
			row = null
			at += SEARCH_STEP
			continue
		if is_bed_due:
			_finish(row)
			row = null
			_add_bed(_site.corners(from, to, 0.12))
		else:
			if row == null:
				row = BayRow.new()
				row.origin = _site.to_world(from)
				row.along = _site.axis
				row.inward = _site.across * side
				row.bay = bay
				row.is_parallel = is_parallel
			row.count += 1
		at += width
	_finish(row)


func _finish(row: BayRow) -> void:
	if row == null or row.count < 2:
		return
	_site.piece_at(row.center_of(floori(row.count * 0.5))).rows.append(row)
	_site.take(row.outline())


func _add_bed(bed: PackedVector2Array) -> void:
	var middle: Vector2 = (bed[0] + bed[2]) * 0.5
	_site.piece_at(middle).beds.append(bed)
	_site.take(bed)
	trees.append(middle)


func _is_reachable(x: float, y: float) -> bool:
	var place: Vector2 = _site.to_world(Vector2(x, y))
	if _site.contains(place):
		return not _site.planner.houses.has(place) and not _site.is_taken(place)
	var road: int = _site.planner.roads.find(place)
	return road >= 0 and _site.planner.roads.tags[road] >= YardPlanner.Way.SERVICE


## Kundenparkplätze vor allen Ladenfronten: ein Fußweg an der Wand, dahinter Doppelreihen mit
## Fahrgassen, soweit der Hof reicht.
func add_customer_bays() -> void:
	const SHORTEST: float = 7.5
	var fronts: Array[YardSite.Rim] = _site.rims.filter(func(rim: YardSite.Rim) -> bool:
		return rim.length() > SHORTEST and _is_shop_front(rim)
	)
	if fronts.is_empty():
		return
	fronts.sort_custom(func(a: YardSite.Rim, b: YardSite.Rim) -> bool: return a.length() > b.length())
	var main: Vector2 = _site.axis
	_keep_entries_open()
	for front: YardSite.Rim in fronts:
		_fill_before(front)
	_site.turn_to(main)


func _is_shop_front(rim: YardSite.Rim) -> bool:
	if rim.kind != YardData.Edge.WALL:
		return false
	var building: BuildingData = _site.planner.building_at((rim.from + rim.to) * 0.5 + rim.out * 0.35)
	return building != null and InteriorPlan.is_enterable(building)


func _fill_before(front: YardSite.Rim) -> void:
	const WALKWAY: float = 3.2
	const AISLE: float = 6.0
	const MODULES: int = 3
	_site.axis = front.along()
	_site.across = front.out
	var line: float = front.from.dot(front.out) - WALKWAY
	_site.extent = Rect2(front.from.dot(_site.axis), line, front.length(), 0.0)
	for _module: int in MODULES:
		_add_row(line - _BAY.y, 1.0, _BAY, false)
		_add_row(line - _BAY.y - AISLE, -1.0, _BAY, false)
		line -= _BAY.y * 2.0 + AISLE


## Einige Stellplätze für Beschäftigte und Kunden an einer langen freien Kante nahe der Straße.
func add_staff_bays() -> void:
	const LEAST_AREA: float = 450.0
	const LEAST_LENGTH: float = 9.0
	const LONGEST: float = 42.0
	if _site.area < LEAST_AREA:
		return
	var best: YardSite.Rim = null
	var most: float = LEAST_LENGTH * 0.5
	for rim: YardSite.Rim in _site.rims:
		if rim.kind != YardData.Edge.FREE or rim.length() < LEAST_LENGTH:
			continue
		var score: float = minf(rim.length(), LONGEST) - _distance_to_road(rim) * 0.4
		if score > most:
			most = score
			best = rim
	if best != null:
		var main: Vector2 = _site.axis
		_add_along(best, true, LONGEST)
		_site.turn_to(main)


func _distance_to_road(rim: YardSite.Rim) -> float:
	var nearest: float = 60.0
	for other: YardSite.Rim in _site.rims:
		if other.way >= YardPlanner.Way.SERVICE:
			nearest = minf(nearest, other.from.distance_to((rim.from + rim.to) * 0.5))
	return nearest
