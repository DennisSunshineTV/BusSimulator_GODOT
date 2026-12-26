class_name PlotDesigner
extends RefCounted
## Gestaltet ein Grundstück: [AccessPlanner] legt Zufahrt und Wege an, [GardenPlanner] den Garten,
## [FencePlanner] die Einfriedung. Dasselbe Grundstück sieht immer gleich aus, weil der Zufall allein
## vom Haus abhängt.

## Ein Auto samt Platz zum Aussteigen.
const _CAR_LENGTH: float = 5.0
## Bis zu diesem Abstand steht ein Haus noch direkt am Gehweg.
const NARROW_FRONT: float = 2.2

var _world: WorldData
var _index: WorldIndex
var _site: PlotSite
var _paving: Plot.Paving


func _init(world: WorldData, index: WorldIndex) -> void:
	_world = world
	_index = index


func design(plot: Plot) -> void:
	_site = PlotSite.new(_world, _index, plot)
	_choose_paving()
	var has_forecourt: bool = not plot.house.trade.is_empty() and _add_forecourt()
	if not has_forecourt:
		var access: AccessPlanner = AccessPlanner.new(_site, _paving)
		access.add_driveways()
		access.add_path()
	_add_terrace()
	_add_cars()
	if _site.chance(0.6):
		_add_bins()
	if _site.chance(0.45):
		_add_mailbox()
	if _site.chance(0.15):
		_add_rain_barrel()
	var garden: GardenPlanner = GardenPlanner.new(_site)
	if _site.front_gap() >= NARROW_FRONT and not has_forecourt:
		garden.add_front()
	garden.add_back()
	FencePlanner.new(_site).enclose()


## Offener, gepflasterter Vorplatz vor einem Laden, mit Tischen vor Café und Gasthaus.
func _add_forecourt() -> bool:
	const TABLE_TRADES: PackedStringArray = [
		"Café", "Eiscafé", "Gasthaus", "Gaststätte", "Restaurant", "Ristorante", "Pizzeria", "Taverne",
		"Imbiss"
	]
	const TABLE_ROOM: float = 3.2
	var front: Rect2 = _site.house
	if _paving == Plot.Paving.GRAVEL:
		_paving = Plot.Paving.PAVERS
	var patch: Plot.Patch = _site.add_entry(front.position, Vector2(front.end.x, front.position.y), _paving)
	if patch == null:
		return false
	if _site.plot.house.trade in TABLE_TRADES and _site.front_gap() > TABLE_ROOM:
		for table: int in floori(front.size.x / TABLE_ROOM):
			_site.add_item(
				Plot.Thing.TABLE, _site.plot.to_world(
					Vector2(front.position.x + (table + 0.5) * TABLE_ROOM, front.position.y - 1.75)
				), _site.plot.along, 1.4
			)
	return true


func _choose_paving() -> void:
	var is_old: bool = _site.front_gap() < NARROW_FRONT
	var choice: float = _site.between(0.0, 1.0)
	if choice < (0.4 if is_old else 0.08):
		_paving = Plot.Paving.COBBLE
	elif choice < 0.72:
		_paving = Plot.Paving.PAVERS
	elif choice < 0.82:
		_paving = Plot.Paving.SLABS
	elif choice < 0.92:
		_paving = Plot.Paving.GRAVEL
	else:
		_paving = Plot.Paving.CONCRETE


func _add_terrace() -> void:
	const HALF_WIDTH: float = 2.1
	const LARGEST_DEPTH: float = 3.1
	var center: float = NAN
	for opening: PlotSite.Opening in _site.openings_of(_site.house_model, BuildingModel.Opening.WINDOW):
		if opening.out.y > 0.7:
			center = opening.center.x
	if is_nan(center):
		if _site.chance(0.5):
			return
		center = _site.house.get_center().x
	var back: float = _site.house.end.y
	var depth: float = minf(LARGEST_DEPTH, _site.area.end.y - back - 0.7)
	if depth < 1.8:
		return
	var paving: Plot.Paving = Plot.Paving.SLABS if _site.chance(0.6) else Plot.Paving.PAVERS
	var patch: Plot.Patch = _site.add_rect(
		Vector2(center - HALF_WIDTH, back - 0.05), Vector2(center + HALF_WIDTH, back + depth), paving
	)
	if patch == null:
		return
	patch.is_level = true
	if depth > 2.7 and _site.chance(0.65):
		_site.add_item(
			Plot.Thing.TABLE, _site.plot.to_world(Vector2(center, back + depth * 0.55)),
			_site.plot.along, 1.4
		)


func _add_cars() -> void:
	const HALF_LANE: float = 1.25
	for patch: Plot.Patch in _site.plot.patches:
		if not patch.is_entry:
			continue
		var front: Vector2 = (patch.corners[0] + patch.corners[1]) * 0.5
		var back: Vector2 = (patch.corners[3] + patch.corners[2]) * 0.5
		var length: float = front.distance_to(back)
		var width: float = patch.corners[0].distance_to(patch.corners[1])
		if width < 2.6 or length < _CAR_LENGTH + 0.4:
			continue
		var direction: Vector2 = (back - front) / length
		var across: Vector2 = (patch.corners[1] - patch.corners[0]) / width
		var lanes: int = clampi(int(width / 2.5), 1, 2)
		for lane: int in lanes:
			var shift: float = (lane - (lanes - 1) * 0.5) * HALF_LANE * 2.0
			var spot: float = length - _CAR_LENGTH * 0.5 - 0.4
			while spot > _CAR_LENGTH * 0.5 + 0.2:
				if _site.chance(0.5 if lanes == 1 else 0.35):
					_add_car(front + direction * spot + across * shift, direction)
				spot -= _CAR_LENGTH + 0.9


## Vor einer Ladentür parkt niemand, und kein Wagen ragt auf den Gehweg.
func _add_car(place: Vector2, direction: Vector2) -> void:
	const SAMPLES: Array[Vector2] = [
		Vector2(0.0, 0.0), Vector2(2.2, 0.95), Vector2(2.2, -0.95), Vector2(-2.2, 0.95), Vector2(-2.2, -0.95),
		Vector2(0.0, 0.95), Vector2(0.0, -0.95), Vector2(2.2, 0.0), Vector2(-2.2, 0.0)
	]
	for sample: Vector2 in SAMPLES:
		var corner: Vector2 = place + direction * sample.x + direction.orthogonal() * sample.y
		if _site.is_on_lane(corner):
			return
		for way: PackedVector2Array in _site.shop_ways():
			if Polygons.contains(way, corner):
				return
	var car: Plot.Car = Plot.Car.new()
	car.place = place
	car.heading = -direction if _site.chance(0.3) else direction
	car.look = _site.random.randi() & 0xFFFFFF
	_site.plot.cars.append(car)
	for offset: float in [-1.4, 0.0, 1.4] as Array[float]:
		_site.take(place + direction * offset, 1.0)


## Mülltonnen in einer Reihe an der Hauswand oder am Anfang der Zufahrt.
func _add_bins() -> void:
	const PITCH: float = 0.68
	var count: int = _site.random.randi_range(2, 4)
	var house: Rect2 = _site.house
	for side: float in [-1.0, 1.0] as Array[float]:
		var x: float = house.position.x - 0.5 if side < 0.0 else house.end.x + 0.5
		var from: Vector2 = Vector2(x, house.position.y + 1.0)
		var is_open: bool = true
		for number: int in count:
			var place: Vector2 = _site.plot.to_world(from + Vector2(0.0, PITCH * number))
			is_open = is_open and _site.plot.contains(place) and _site.is_free(place, 0.32)
		if not is_open:
			continue
		for number: int in count:
			_site.add_item(
				Plot.Thing.BIN, _site.plot.to_world(from + Vector2(0.0, PITCH * number)),
				_site.plot.along * side, 0.35
			)
		return


## Freistehender Briefkasten am Gehweg neben Weg oder Zufahrt.
func _add_mailbox() -> void:
	const SETBACK: float = 0.55
	for patch: Plot.Patch in _site.plot.patches:
		if not patch.is_entry:
			continue
		var left: Vector2 = _site.plot.to_local(patch.corners[0])
		var right: Vector2 = _site.plot.to_local(patch.corners[1])
		for x: float in [left.x - 0.4, right.x + 0.4] as Array[float]:
			var place: Vector2 = _site.plot.to_world(Vector2(x, _site.front_edge(x) + SETBACK))
			if _site.is_free(place, 0.25):
				_site.add_item(Plot.Thing.MAILBOX, place, -_site.plot.inward, 0.3)
				return


## Regentonne an einer hinteren Hausecke, unter dem Fallrohr.
func _add_rain_barrel() -> void:
	const RADIUS: float = 0.34
	var house: Rect2 = _site.house
	for x: float in [house.position.x + 0.5, house.end.x - 0.5] as Array[float]:
		var place: Vector2 = _site.plot.to_world(Vector2(x, house.end.y + RADIUS + 0.05))
		if _site.is_free(place, RADIUS):
			_site.add_item(Plot.Thing.RAIN_BARREL, place, _site.plot.inward, RADIUS)
			return
