class_name MarketDesign
extends RefCounted
## Supermarkt, Getränkemarkt, Baumarkt und andere große Läden mit Regalgängen.

const _Topic := Assortment.Topic
## Raum für einen Einkaufswagen zwischen zwei Regalreihen.
const _AISLE: float = 2.0
const _MODULE: Vector2 = Vector2(1.33, 1.0)
const _ROWS_PER_BLOCK: int = 7

const _FOOD: Array[Assortment.Topic] = [
	_Topic.GROCERY, _Topic.SWEETS, _Topic.GROCERY, _Topic.DRINKS, _Topic.HOUSEHOLD, _Topic.COSMETIC, _Topic.GROCERY,
	_Topic.SPIRITS,
]
const _HARDWARE: Array[Assortment.Topic] = [
	_Topic.TOOLS, _Topic.ELECTRIC, _Topic.TOOLS, _Topic.GARDEN, _Topic.HOUSEHOLD
]
const _COUNTRY: Array[Assortment.Topic] = [_Topic.GARDEN, _Topic.TOOLS, _Topic.GROCERY, _Topic.GARDEN, _Topic.HOUSEHOLD]
const _BEVERAGES: Array[Assortment.Topic] = [_Topic.DRINKS, _Topic.SPIRITS, _Topic.DRINKS, _Topic.SWEETS]
## Sortimente der Fachmärkte; alle übrigen führen Lebensmittel.
const _SPECIAL: Dictionary[String, Array] = {
	"Getränkemarkt": _BEVERAGES, "Baumarkt": _HARDWARE, "Großhandel": _HARDWARE, "Landhandel": _COUNTRY,
	"Gartencenter": [_Topic.GARDEN, _Topic.GARDEN, _Topic.TOOLS, _Topic.WARES],
	"Baustoffe": [_Topic.PAINT, _Topic.TOOLS, _Topic.PAINT, _Topic.ELECTRIC],
	"Bastelbedarf": [_Topic.PAINT, _Topic.BOOKS, _Topic.WARES, _Topic.TOYS],
	"Spielwaren": [_Topic.TOYS, _Topic.TOYS, _Topic.BOOKS, _Topic.SPORT],
	"Babymarkt": [_Topic.TOYS, _Topic.FOLDED, _Topic.HOUSEHOLD, _Topic.TOYS],
	"Tierbedarf": [_Topic.PET, _Topic.PET, _Topic.TOYS, _Topic.HOUSEHOLD],
	"Drogerie": [_Topic.COSMETIC, _Topic.HOUSEHOLD, _Topic.MEDICINE, _Topic.COSMETIC, _Topic.SWEETS],
	"Kaufhaus": [_Topic.FOLDED, _Topic.WARES, _Topic.TOYS, _Topic.COSMETIC, _Topic.SHOES, _Topic.BOOKS],
	"Sonderposten": [_Topic.WARES, _Topic.HOUSEHOLD, _Topic.TOYS, _Topic.SWEETS, _Topic.TOOLS, _Topic.PAINT],
}
const _SIGNS: Dictionary[Assortment.Topic, String] = {
	_Topic.GROCERY: "Lebensmittel", _Topic.SWEETS: "Süßes & Knabbern", _Topic.DRINKS: "Getränke",
	_Topic.HOUSEHOLD: "Haushalt", _Topic.COSMETIC: "Drogerie", _Topic.SPIRITS: "Wein & Spirituosen",
	_Topic.TOOLS: "Werkzeug", _Topic.ELECTRIC: "Elektro", _Topic.GARDEN: "Garten",
	_Topic.TOYS: "Spielwaren", _Topic.PET: "Tierfutter", _Topic.PAINT: "Farben & Lacke", _Topic.SPORT: "Sport",
	_Topic.WARES: "Haushaltswaren", _Topic.FOLDED: "Textilien", _Topic.BOOKS: "Bücher & Papier",
	_Topic.SHOES: "Schuhe", _Topic.MEDICINE: "Gesundheit",
}

var _canvas: InteriorCanvas
var _layout: RoomLayout
var _plan: InteriorPlan
var _style: RoomStyle
var _topics: Array[Assortment.Topic]
var _is_grocer: bool


static func furnish(canvas: InteriorCanvas, layout: RoomLayout, plan: InteriorPlan, style: RoomStyle) -> void:
	var design: MarketDesign = MarketDesign.new()
	design._canvas = canvas
	design._layout = layout
	design._plan = plan
	design._style = style
	var trade: String = plan.building.trade
	design._is_grocer = trade in ["Supermarkt", "Lebensmittel"]
	design._topics = topics_of(trade)
	design._add_checkouts()
	if not plan.building.annex_brand.is_empty() or not plan.building.annex.is_empty():
		design._add_annex()
	if design._is_grocer:
		design._add_produce()
	design._add_walls()
	design._add_gondolas()


static func topics_of(trade: String) -> Array[Assortment.Topic]:
	var result: Array[Assortment.Topic] = []
	result.assign(_SPECIAL.get(trade, _FOOD) as Array)
	return result


## Kassen neben dem Eingang, auf der Seite mit mehr Platz.
func _add_checkouts() -> void:
	const FOOTPRINT: Vector2 = Vector2(1.15, 3.5)
	const PITCH: float = 2.1
	var area: float = Polygons.area(_plan.room)
	var wanted: int = 4 if area > 900.0 else 2 if area > 300.0 else 1
	var side: float = 1.0 if _layout.extent.end.x > -_layout.extent.position.x else -1.0
	var start: float = _plan.door.width() * 0.5 + 1.3
	var placed: int = 0
	for turn: float in [side, -side] as Array[float]:
		for index: int in 7:
			if placed == wanted:
				return
			var center: Vector2 = Vector2(turn * (start + index * PITCH), 2.9)
			var place: Transform3D = _layout.put(center, FOOTPRINT, Vector2(0.0, 1.0))
			if RoomLayout.is_nowhere(place):
				continue
			placed += 1
			var is_open: bool = placed <= ceili(wanted * 0.5)
			Counters.checkout(_canvas, place, placed, _style.accent, is_open)
			if is_open:
				var seat: Transform3D = place * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-0.42, 0.0, -0.95))
				_canvas.spot(seat, Vector3.ZERO, false, true)
				_canvas.spot(place, Vector3(0.62, 0.0, -0.3), true)
		_layout.keep_free(Rect2(turn * 1.0 - 3.5, 4.6, 7.0, 1.6))
	if placed == 0:
		BoothDesign.add_spare_till(_canvas, _layout, _style)


## Bäcker oder anderer Untermieter mit eigener Theke gleich vorn.
func _add_annex() -> void:
	const FOOTPRINT: Vector2 = Vector2(4.6, 2.5)
	var order: Array[int] = []
	order.assign(range(_plan.room.size()))
	order.sort_custom(func(a: int, b: int) -> bool:
		return (_plan.wall_from(a) + _plan.wall_to(a)).length() < (_plan.wall_from(b) + _plan.wall_to(b)).length())
	var places: Array[Transform3D] = _layout.along_walls(FOOTPRINT, 0.0, 1, PackedInt32Array(order))
	if places.is_empty():
		return
	ShopDesign.bakery_counter(_canvas, places[0], FOOTPRINT.x, _style.wood, false)
	var label: String = _plan.building.annex_brand
	if label.is_empty():
		label = _plan.building.annex
	_canvas.box(
		places[0], Vector3(0.0, 2.55, -1.05), Vector3(3.2, 0.5, 0.06), Color(0.32, 0.17, 0.1), InteriorCanvas.Look.WOOD,
		0.3, 0
	)
	_canvas.label(places[0], Vector3(0.0, 2.55, -1.0), label, 0.26, 2.9, Color(0.95, 0.88, 0.7))


func _add_produce() -> void:
	const FOOTPRINT: Vector2 = Vector2(2.4, 1.25)
	var front: Rect2 = Rect2(_layout.extent.position.x + 1.0, 4.2, _layout.extent.size.x - 2.0, 5.2)
	var stands: int = 0
	for place: Transform3D in _layout.grid(FOOTPRINT, Vector2(4.4, 3.1), Vector2(0.0, -1.0), front, 0.9, 6):
		stands += 1
		Shelving.produce(_canvas, place, Vector3(FOOTPRINT.x, 1.0, FOOTPRINT.y))
		# Davor braucht es Platz zum Aussuchen, auch wenn dort eine Wand für Regale wäre.
		var middle: Vector2 = Vector2(place.origin.x, -place.origin.z - FOOTPRINT.y * 0.5 - 0.6)
		_layout.keep_free(Rect2(middle - Vector2(1.7, 0.55), Vector2(3.4, 1.1)))
		if stands % 3 == 1:
			_canvas.spot(place, Vector3(0.4, 0.0, 1.05), true)
	if stands > 0:
		_hang_sign(Vector2(front.get_center().x, 7.0), "Obst & Gemüse", Vector2(0.0, -1.0))


## Kühlung an der Rückwand, Regale an den übrigen Wänden.
func _add_walls() -> void:
	const COOLER: Vector2 = Vector2(2.25, 0.85)
	const RACK: Vector2 = Vector2(1.33, 0.5)
	var tall: float = minf(2.15, _plan.height - 0.3)
	if _is_grocer or _plan.building.trade == "Getränkemarkt":
		var topic: Assortment.Topic = _Topic.CHILLED if _is_grocer else _Topic.DRINKS
		var most: int = 12 if _is_grocer else 2
		for place: Transform3D in _layout.along_walls(COOLER, 2.0, most, PackedInt32Array([_layout.back_wall()])):
			Shelving.cooler(_canvas, place, Vector3(COOLER.x, tall, COOLER.y), topic)
	if _plan.building.trade == "Getränkemarkt":
		for place: Transform3D in _layout.along_walls(Vector2(1.72, 0.98), 0.0, 26):
			Shelving.crates(_canvas, place, 4, 3, _canvas.random.randi_range(3, 5))
	var index: int = 0
	for place: Transform3D in _layout.along_walls(RACK, 2.0):
		var topic: Assortment.Topic = _topics[floori(index / 5.0) % _topics.size()]
		Shelving.rack(_canvas, place, Vector3(RACK.x, tall, RACK.y), 5, topic)
		index += 1
	# Unter hoch liegenden Fenstern passt nur ein niedriges Regal.
	const LOW: float = 1.3
	for place: Transform3D in _layout.along_walls(RACK, LOW):
		var topic: Assortment.Topic = _topics[floori(index / 5.0) % _topics.size()]
		Shelving.rack(_canvas, place, Vector3(RACK.x, LOW, RACK.y), 3, topic)
		index += 1


func _add_gondolas() -> void:
	const FRONT: float = 6.4
	var area: Rect2 = _layout.extent
	var first: float = (9.6 if _is_grocer and area.end.y > 16.0 else FRONT) if area.end.y > 10.0 else 3.6
	var columns: int = floori((area.size.x - 5.0) / (_MODULE.y + _AISLE)) + 1
	var start: float = area.get_center().x - (columns - 1) * (_MODULE.y + _AISLE) * 0.5
	_add_promotions(first)
	var has_freezers: bool = _is_grocer and columns > 4
	for column: int in columns:
		var x: float = start + column * (_MODULE.y + _AISLE)
		var topic: Assortment.Topic = _topics[column % _topics.size()]
		var other: Assortment.Topic = _topics[(column + 1) % _topics.size()]
		var is_cold: bool = has_freezers and column == floori(columns / 2.0)
		var row: int = 0
		var y: float = first + _MODULE.x * 0.5
		var began: float = INF
		var ended: float = 0.0
		while y < area.end.y - 2.6:
			if row == _ROWS_PER_BLOCK:
				row = 0
				y += _AISLE * 0.9
				continue
			if _stand(Vector2(x, y), topic, other, is_cold):
				began = minf(began, y)
				ended = y
			row += 1
			y += _MODULE.x
		if began == INF:
			continue
		if not is_cold:
			_cap(Vector2(x, began - _MODULE.x * 0.5), Vector2(0.0, -1.0), other)
			_cap(Vector2(x, ended + _MODULE.x * 0.5), Vector2(0.0, 1.0), topic)
		_hang_sign(Vector2(x, began), "Tiefkühl" if is_cold else _SIGNS[topic], Vector2(0.0, -1.0))
		if ended - began > 3.0 and column % 2 == 0:
			var walk: InteriorCanvas.Spot = _canvas.spot(
				RoomLayout.at(Vector2(x + (_MODULE.y + _AISLE) * 0.5, began), Vector2(0.0, 1.0)), Vector3.ZERO
			)
			walk.goal = RoomShell.lift(Vector2(x + (_MODULE.y + _AISLE) * 0.5, ended), 0.0)


## Aktionsregal quer vor dem Ende einer Regalreihe.
func _cap(end: Vector2, facing: Vector2, topic: Assortment.Topic) -> void:
	const DEPTH: float = 0.42
	var center: Vector2 = end + facing * (DEPTH * 0.5 + 0.02)
	if not _layout.fits(center, Vector2(_MODULE.y, DEPTH), facing):
		return
	_layout.claim(center, Vector2(_MODULE.y, DEPTH), facing)
	Shelving.rack(
		_canvas, RoomLayout.at(center, facing), Vector3(_MODULE.y, 1.7, DEPTH),
		4, topic, Color(0.82, 0.82, 0.8), _style.accent
	)


## Paletten mit Aktionsware im freien Bereich vor den Regalen.
func _add_promotions(first: float) -> void:
	if first < 6.0:
		return
	var free: Rect2 = Rect2(_layout.extent.position.x + 1.5, first - 2.6, _layout.extent.size.x - 3.0, 1.3)
	for place: Transform3D in _layout.grid(Vector2(1.2, 0.8), Vector2(5.2, 1.3), Vector2(0.0, -1.0), free, 0.75, 6):
		Shelving.pallet(_canvas, place, _topics[_canvas.random.randi() % _topics.size()])


## Stellt ein Regalstück, wenn ringsum ein Gang frei bleibt.
func _stand(center: Vector2, topic: Assortment.Topic, other: Assortment.Topic, is_cold: bool) -> bool:
	const FACING: Vector2 = Vector2(1.0, 0.0)
	# Auch vor den Enden der Reihe führt ein Gang an den Wandregalen vorbei.
	const BEYOND: float = 1.5
	if not _layout.is_inside(center, Vector2(_MODULE.x + BEYOND * 2.0, _MODULE.y), FACING):
		return false
	if not _layout.fits(center, Vector2(_MODULE.x, _MODULE.y + _AISLE * 1.4), FACING):
		return false
	_layout.claim(center, _MODULE, FACING)
	var place: Transform3D = RoomLayout.at(center, FACING)
	if is_cold:
		Shelving.freezer(_canvas, place, Vector3(_MODULE.x, 0.88, _MODULE.y))
	else:
		Shelving.gondola(_canvas, place, Vector3(_MODULE.x, 1.7, _MODULE.y), 5, topic, other)
	return true


func _hang_sign(over: Vector2, text: String, facing: Vector2) -> void:
	if _plan.height < 2.9 or not Geometry2D.is_point_in_polygon(over, _plan.room):
		return
	var place: Transform3D = RoomLayout.at(over, facing)
	var y: float = minf(_plan.height - 0.55, 2.9)
	_canvas.box(place, Vector3(0.0, y, 0.0), Vector3(1.7, 0.34, 0.03), _style.accent, InteriorCanvas.Look.PAINT, 0.3, 0)
	for side: float in [-0.7, 0.7] as Array[float]:
		_canvas.tube(place, Vector3(side, y + 0.17, 0.0), Vector3(side, _plan.height, 0.0), 0.004, Color(0.5, 0.5, 0.5))
	for turn: float in [0.0, PI] as Array[float]:
		_canvas.label(
			place * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO), Vector3(0.0, y, 0.02), text, 0.15, 1.55, Color.WHITE
		)
