class_name TenantSplitter
extends RefCounted
## Teilt Gebäude, in denen mehrere Geschäfte liegen, in eigenständige Abschnitte: Fachmarktzeilen,
## Einkaufszentren und Geschäftshäuser. Jeder Abschnitt reicht bis zu einer Außenwand und bekommt
## dort seinen Eingang. Die Reihenfolge entspricht der Lage der Einträge in der Karte.


## Rechteck im Bezug des Gebäudes, das einem Mieter gehört.
class Cell:
	extends RefCounted
	var tenant: TradeCatalog.Entry
	var area: Rect2

	func _init(p_tenant: TradeCatalog.Entry, p_area: Rect2) -> void:
		tenant = p_tenant
		area = p_area


## Schmaler wird kein Laden.
const _NARROWEST: float = 6.5
const _LEAST_AREA: float = 45.0
## Ab dieser Tiefe passen zwei Reihen Rücken an Rücken.
const _DEEP: float = 40.0
const _DEEP_ENOUGH: float = 17.0
## Liegt eine Ecke so nah an der Trennwand, rückt die Wand auf sie.
const _SNAP: float = 0.8
## Platzbedarf im Vergleich zu einem kleinen Laden.
const _WEIGHTS: Dictionary[String, float] = {
	"Supermarkt": 4.0, "Baumarkt": 4.0, "Kaufhaus": 3.5, "Möbel": 3.5, "Sport": 3.0, "Spielwaren": 3.0,
	"Babymarkt": 3.0, "Gartencenter": 3.0, "Getränkemarkt": 2.5, "Sonderposten": 2.5, "Tierbedarf": 2.5,
	"Drogerie": 2.0, "Küchen": 2.0, "Betten": 2.0, "Fahrräder": 2.0, "Bastelbedarf": 2.0, "Elektro": 2.0,
	"Bodenbeläge": 2.0, "Mode": 1.7, "Schuhe": 1.7,
}

var _houses: BuildingCollector


func _init(houses: BuildingCollector) -> void:
	_houses = houses


## Teilt das Gebäude [param number] auf und liefert die Teile mit Geschäft, so viele der ersten
## [param all] Mieter hineinpassen; leer, wenn das Gebäude ganz bleibt.
func split(number: int, all: Array[TradeCatalog.Entry]) -> Array[BuildingData]:
	var building: BuildingData = _houses.buildings[number]
	var frame: Transform2D = _frame_of(building.footprint)
	var extent: Rect2 = _extent_of(frame.affine_inverse() * building.footprint)
	var per_row: int = floori(extent.size.x / _NARROWEST)
	var rows: int = 1
	if all.size() > per_row and extent.size.y > _DEEP_ENOUGH or all.size() > 5 and extent.size.y > _DEEP:
		rows = 2
	var most: int = mini(per_row * rows, floori(Polygons.area(building.footprint) / _LEAST_AREA))
	if most < 2:
		return []
	var tenants: Array[TradeCatalog.Entry] = all.slice(0, most)
	var parts: Array[BuildingData] = []
	for cell: Cell in _cells(tenants, frame, extent, rows, building.footprint):
		parts.append_array(_cut(building, frame, cell, parts.size()))
	_houses.replace(number, parts)
	return parts.filter(func(part: BuildingData) -> bool: return not part.trade.is_empty())


## Bezug mit x entlang der längeren Seite des Gebäudes.
static func _frame_of(footprint: PackedVector2Array) -> Transform2D:
	var longest: Vector2 = Vector2.ZERO
	for index: int in footprint.size():
		var edge: Vector2 = footprint[index] - footprint[index - 1]
		if edge.length() > longest.length():
			longest = edge
	var frame: Transform2D = Transform2D(longest.angle(), footprint[0])
	var size: Vector2 = _extent_of(frame.affine_inverse() * footprint).size
	return frame if size.x >= size.y else Transform2D(longest.angle() + PI * 0.5, footprint[0])


static func _extent_of(points: PackedVector2Array) -> Rect2:
	var result: Rect2 = Rect2(points[0], Vector2.ZERO)
	for point: Vector2 in points:
		result = result.expand(point)
	return result


static func _cells(
	tenants: Array[TradeCatalog.Entry], frame: Transform2D, extent: Rect2, rows: int, footprint: PackedVector2Array
) -> Array[Cell]:
	var inverse: Transform2D = frame.affine_inverse()
	var corners: PackedVector2Array = inverse * footprint
	var order: Array[TradeCatalog.Entry] = tenants.duplicate()
	order.sort_custom(func(a: TradeCatalog.Entry, b: TradeCatalog.Entry) -> bool:
		return (inverse * a.place).y < (inverse * b.place).y)
	var result: Array[Cell] = []
	var middle: float = _snapped(extent.get_center().y, corners, false)
	var taken: int = 0
	for row: int in rows:
		var last: int = order.size() if row == rows - 1 else ceili(order.size() * 0.5)
		var line: Array[TradeCatalog.Entry] = order.slice(taken, last)
		taken = last
		line.sort_custom(func(a: TradeCatalog.Entry, b: TradeCatalog.Entry) -> bool:
			return (inverse * a.place).x < (inverse * b.place).x)
		var from: float = extent.position.y - 1.0 if row == 0 else middle
		var to: float = extent.end.y + 1.0 if row == rows - 1 else middle
		var widths: PackedFloat32Array = _widths(line, extent.size.x)
		var left: float = extent.position.x - 1.0
		var run: float = extent.position.x
		for index: int in line.size():
			run += widths[index]
			var right: float = extent.end.x + 1.0 if index == line.size() - 1 else _snapped(run, corners, true)
			result.append(Cell.new(line[index], Rect2(left, from, right - left, to - from)))
			left = right
	return result


static func _snapped(value: float, corners: PackedVector2Array, along: bool) -> float:
	var best: float = _SNAP
	var result: float = value
	for corner: Vector2 in corners:
		var at: float = corner.x if along else corner.y
		if absf(at - value) < best:
			best = absf(at - value)
			result = at
	return result


## Breiten nach Platzbedarf, keine schmaler als [constant _NARROWEST].
static func _widths(line: Array[TradeCatalog.Entry], length: float) -> PackedFloat32Array:
	var total: float = 0.0
	for entry: TradeCatalog.Entry in line:
		total += _weight_of(entry)
	var spare: float = length - _NARROWEST * line.size()
	var result: PackedFloat32Array = []
	for entry: TradeCatalog.Entry in line:
		result.append(_NARROWEST + spare * _weight_of(entry) / total)
	return result


static func _weight_of(entry: TradeCatalog.Entry) -> float:
	return _WEIGHTS.get(entry.trade, 1.0)


## Der größte Teil im Rechteck wird zum Geschäft, abgetrennte Reste bleiben Gebäude.
static func _cut(building: BuildingData, frame: Transform2D, cell: Cell, first: int) -> Array[BuildingData]:
	const SPECK: float = 4.0
	var area: Rect2 = cell.area
	var box: PackedVector2Array = frame * PackedVector2Array([
		area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)
	])
	var result: Array[BuildingData] = []
	var largest: BuildingData = null
	for piece: PackedVector2Array in Polygons.intersect(building.footprint, box):
		var ring: PackedVector2Array = BuildingCollector.simplify(piece)
		if ring.size() < 3 or Polygons.area(ring) < SPECK:
			continue
		if not Polygons.is_clockwise(ring):
			ring.reverse()
		var part: BuildingData = building.duplicate()
		part.footprint = ring
		part.variation = hash([building.variation, first + result.size()])
		if first + result.size() > 0:
			part.name = ""
		if largest == null or Polygons.area(ring) > Polygons.area(largest.footprint):
			largest = part
		result.append(part)
	if largest != null:
		TradePlanner.open(largest, cell.tenant)
	return result
