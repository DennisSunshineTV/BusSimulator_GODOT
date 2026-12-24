class_name PlotDesigner
extends RefCounted
## Legt auf einem Grundstück Zufahrt, Wege, Terrasse und Garten an. Dasselbe Grundstück sieht
## immer gleich aus, weil der Zufall allein vom Haus abhängt.

const _DRIVEWAY_WIDTH: float = 3.0
const _PATH_HALF_WIDTH: float = 0.65
const _LEAST_GATE_HALF_WIDTH: float = 0.75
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
		_add_driveways()
		_add_path()
	_add_terrace()
	_add_cars()
	if _site.chance(0.6):
		_add_bins()
	if _site.chance(0.45):
		_add_mailbox()
	if _site.chance(0.15):
		_add_rain_barrel()
	if _site.front_gap() >= NARROW_FRONT and not has_forecourt:
		_add_front_garden()
	_add_back_garden()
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


func _add_driveways() -> void:
	var has_entry: bool = false
	for building: BuildingData in _site.plot.buildings:
		match building.kind:
			WorldTypes.BuildingKind.GARAGE:
				has_entry = _pave_to_gate(building, BuildingModel.Opening.GARAGE_DOOR, 0.35) or has_entry
			WorldTypes.BuildingKind.FARM:
				has_entry = _pave_to_gate(building, BuildingModel.Opening.GATE, 0.7) or has_entry
			WorldTypes.BuildingKind.CANOPY:
				has_entry = _pave_carport(building) or has_entry
	if not has_entry and _site.chance(0.78):
		_pave_beside_house()


## Zufahrt vor alle Tore eines Gebäudes; seitlich gerichtete Tore bekommen einen Vorplatz.
func _pave_to_gate(building: BuildingData, kind: BuildingModel.Opening, margin: float) -> bool:
	const APRON: float = 5.6
	var gates: Array[PlotSite.Opening] = _site.openings_of(_site.model_of(building), kind)
	if gates.is_empty():
		return false
	var main: PlotSite.Opening = gates[0]
	for gate: PlotSite.Opening in gates:
		main = gate if gate.half_width > main.half_width else main
	var out: Vector2 = main.out
	var across: Vector2 = Vector2(-out.y, out.x)
	var left: Vector2 = main.center
	var right: Vector2 = main.center
	for gate: PlotSite.Opening in gates:
		# Stalltüren an anderen Wänden brauchen keine Zufahrt.
		if gate.out.dot(out) < 0.9 or gate.half_width < _LEAST_GATE_HALF_WIDTH:
			continue
		var half: Vector2 = across * (gate.half_width + margin)
		for end: Vector2 in [gate.center - half, gate.center + half] as Array[Vector2]:
			left = end if (end - left).dot(across) < 0.0 else left
			right = end if (end - right).dot(across) > 0.0 else right
	if out.y < -0.6:
		# Das Tor zeigt zur Straße.
		var near: Vector2 = left if left.x < right.x else right
		var far: Vector2 = right if left.x < right.x else left
		return _site.add_entry(near, far, _paving) != null
	if absf(out.x) < 0.6:
		return false
	var apron: PackedVector2Array = [left, right, right + out * APRON, left + out * APRON]
	var low: float = minf(left.y, right.y)
	var from: float = minf(left.x + out.x * 1.6, left.x + out.x * APRON)
	var to: float = maxf(left.x + out.x * 1.6, left.x + out.x * APRON)
	if _site.add_entry(Vector2(from, low), Vector2(to, low), _paving) == null:
		return false
	_site.add_patch(apron, _paving, false)
	return true


func _pave_carport(building: BuildingData) -> bool:
	var low: Vector2 = Vector2(INF, INF)
	var high: Vector2 = Vector2(-INF, -INF)
	for point: Vector2 in building.footprint:
		low = low.min(_site.plot.to_local(point))
		high = high.max(_site.plot.to_local(point))
	if high.x - low.x > 9.0:
		return false
	return _site.add_entry(Vector2(low.x, low.y), Vector2(high.x, low.y), _paving) != null


## Stellplatz ohne Garage: neben dem Haus, sonst davor.
func _pave_beside_house() -> void:
	const GAP: float = 0.35
	var house: Rect2 = _site.house
	var depth: float = maxf(house.position.y + _site.between(1.5, 5.0), 5.6)
	var middle: float = minf(depth, _site.area.end.y) * 0.5
	var spaces: Array[Vector2] = []
	for direction: float in [-1.0, 1.0] as Array[float]:
		var wall: float = house.position.x - GAP if direction < 0.0 else house.end.x + GAP
		var reach: float = 0.0
		while reach < 6.0 and _site.plot.contains(
			_site.plot.to_world(Vector2(wall + direction * (reach + 0.3), middle))
		):
			reach += 0.3
		if reach >= 2.7:
			var width: float = minf(reach - 0.1, _DRIVEWAY_WIDTH)
			spaces.append(Vector2(minf(wall, wall + direction * width), width))
	if not spaces.is_empty():
		var space: Vector2 = spaces[_site.random.randi_range(0, spaces.size() - 1)]
		if _site.add_entry(Vector2(space.x, depth), Vector2(space.x + space.y, depth), _paving) != null:
			return
	if _site.front_gap() > 5.8 and _site.chance(0.7):
		var corner: float = house.position.x if _site.chance(0.5) else house.end.x - _DRIVEWAY_WIDTH
		_site.add_entry(
			Vector2(corner, house.position.y - 0.4),
			Vector2(corner + _DRIVEWAY_WIDTH, house.position.y - 0.4), _paving
		)


## Weg von der Haustür zum Gehweg oder zur Zufahrt.
func _add_path() -> void:
	var doors: Array[PlotSite.Opening] = _site.openings_of(_site.house_model, BuildingModel.Opening.DOOR)
	if doors.is_empty():
		return
	var door: PlotSite.Opening = doors[0]
	var paving: Plot.Paving = Plot.Paving.SLABS if _paving == Plot.Paving.GRAVEL else _paving
	if door.out.y < -0.7:
		if door.center.y - _or_zero(_site.street_edge(door.center.x)) < 0.4:
			return
		if _site.front_gap() >= NARROW_FRONT + 1.0 and _join_driveway(door, paving):
			return
		_site.add_entry(
			door.center + Vector2(-_PATH_HALF_WIDTH, 0.0), door.center + Vector2(_PATH_HALF_WIDTH, 0.0),
			paving
		)
	elif absf(door.out.x) > 0.7:
		# Tür an der Seite: am Haus entlang nach vorn.
		var near: float = door.center.x
		var far: float = door.center.x + signf(door.out.x) * 1.5
		if _is_paved(Vector2((near + far) * 0.5, door.center.y)):
			return
		_site.add_entry(
			Vector2(minf(near, far), door.center.y + 0.8), Vector2(maxf(near, far), door.center.y + 0.8),
			paving
		)


static func _or_zero(value: float) -> float:
	return 0.0 if is_nan(value) else value


func _is_paved(local: Vector2) -> bool:
	var place: Vector2 = _site.plot.to_world(local)
	for patch: Plot.Patch in _site.plot.patches:
		if Geometry2D.is_point_in_polygon(place, patch.corners):
			return true
	return false


## Kurzer Weg vor dem Haus zur nahen Zufahrt statt eines eigenen Zugangs.
func _join_driveway(door: PlotSite.Opening, paving: Plot.Paving) -> bool:
	for patch: Plot.Patch in _site.plot.patches:
		if not patch.is_entry:
			continue
		var left: float = _site.plot.to_local(patch.corners[0]).x
		var right: float = _site.plot.to_local(patch.corners[1]).x
		var is_right: bool = left > door.center.x
		var gap: float = left - door.center.x if is_right else door.center.x - right
		if gap < 0.5 or gap > 7.0 or _site.chance(0.35):
			continue
		var from: float = door.center.x - 0.75 if is_right else right - 0.05
		var to: float = left + 0.05 if is_right else door.center.x + 0.75
		var back: float = door.center.y
		if _site.add_rect(Vector2(from, back - 1.6), Vector2(to, back), paving) != null:
			return true
	return false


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


func _add_car(place: Vector2, direction: Vector2) -> void:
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
			var place: Vector2 = _site.plot.to_world(Vector2(x, _or_zero(_site.street_edge(x)) + SETBACK))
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


func _add_front_garden() -> void:
	var house: Rect2 = _site.house
	var choice: float = _site.between(0.0, 1.0)
	if choice < 0.4:
		_plant_house_bed()
	elif choice < 0.55:
		_lay_gravel_garden()
	var edge: float = _or_zero(_site.street_edge(house.get_center().x))
	var depth: float = house.position.y - edge
	var width: float = _site.area.size.x
	if depth > 4.2 and _site.chance(0.4):
		var tree: Vector2 = Vector2(
			_site.area.position.x + _site.between(0.15, 0.85) * width, edge + depth * _site.between(0.35, 0.6)
		)
		var species: TreeSpecies.Id = TreeSpecies.Id.FRUIT if _site.chance(0.6) else TreeSpecies.Id.BIRCH
		var size: float = _site.between(0.6, 0.85) if species == TreeSpecies.Id.FRUIT else _site.between(0.4, 0.55)
		_site.try_plant(species, _site.plot.to_world(tree), size)
	for _shrub: int in _site.random.randi_range(1, 2 + int(width / 5.0)):
		var place: Vector2 = Vector2(
			_site.area.position.x + _site.between(0.05, 0.95) * width, edge + depth * _site.between(0.2, 0.9)
		)
		_site.try_plant(_shrub_species(), _site.plot.to_world(place), _site.between(0.4, 0.7))
	if _site.chance(0.12):
		var lantern: Vector2 = _site.plot.to_world(Vector2(house.position.x + 0.8, edge + depth * 0.5))
		if _site.is_free(lantern, 0.4):
			_site.add_item(Plot.Thing.LANTERN, lantern, _site.plot.inward, 0.3)


func _shrub_species() -> TreeSpecies.Id:
	var choice: float = _site.between(0.0, 1.0)
	if choice < 0.5:
		return TreeSpecies.Id.FLOWERING
	return TreeSpecies.Id.BUSH if choice < 0.82 else TreeSpecies.Id.THUJA


## Beet entlang der Hausfront, an der Tür unterbrochen.
func _plant_house_bed() -> void:
	const DEPTH: float = 1.0
	var house: Rect2 = _site.house
	var front: float = house.position.y
	var door: float = NAN
	for opening: PlotSite.Opening in _site.openings_of(_site.house_model, BuildingModel.Opening.DOOR):
		if opening.out.y < -0.7:
			door = opening.center.x
	var spans: Array[Vector2] = [Vector2(house.position.x + 0.2, house.end.x - 0.2)]
	if not is_nan(door):
		spans = [Vector2(house.position.x + 0.2, door - 1.1), Vector2(door + 1.1, house.end.x - 0.2)]
	for span: Vector2 in spans:
		if span.y - span.x < 1.2:
			continue
		var middle: Vector2 = _site.plot.to_world(Vector2((span.x + span.y) * 0.5, front - DEPTH * 0.6))
		if not _site.is_free(middle, 0.4):
			continue
		if _site.add_rect(
			Vector2(span.x, front - DEPTH), Vector2(span.y, front - 0.1), Plot.Paving.BED
		) == null:
			continue
		var x: float = span.x + 0.45
		while x < span.y - 0.3:
			var place: Vector2 = _site.plot.to_world(Vector2(x, front - DEPTH * _site.between(0.45, 0.65)))
			_site.add_plant(_shrub_species(), place, _site.between(0.28, 0.5))
			x += _site.between(0.7, 1.2)


## Pflegeleichter Vorgarten aus Splitt mit einzelnen Gehölzen.
func _lay_gravel_garden() -> void:
	const SETBACK: float = 0.7
	var house: Rect2 = _site.house
	var back: float = house.position.y - 0.15
	var cuts: PackedFloat32Array = [house.position.x, house.end.x]
	for patch: Plot.Patch in _site.plot.patches:
		for corner: Vector2 in patch.corners:
			var x: float = _site.plot.to_local(corner).x
			if x > house.position.x and x < house.end.x:
				cuts.append(x)
	cuts.sort()
	for index: int in cuts.size() - 1:
		var left: float = cuts[index] + 0.15
		var right: float = cuts[index + 1] - 0.15
		# Die Straße verläuft oft schräg zum Haus.
		var near_left: float = _or_zero(_site.street_edge(left)) + SETBACK
		var near_right: float = _or_zero(_site.street_edge(right)) + SETBACK
		var near: float = maxf(near_left, near_right)
		if right - left < 1.1 or back - near < 0.8:
			continue
		if _is_paved(Vector2((left + right) * 0.5, (near + back) * 0.5)):
			continue
		if _site.add_patch(
			[
				Vector2(left, near_left), Vector2(right, near_right), Vector2(right, back),
				Vector2(left, back)
			],
			Plot.Paving.GRAVEL, false
		) == null:
			continue
		for _number: int in _site.random.randi_range(1, 3):
			var at: Vector2 = Vector2(
				lerpf(left, right, _site.between(0.2, 0.8)), lerpf(near, back, _site.between(0.2, 0.8))
			)
			var species: TreeSpecies.Id = TreeSpecies.Id.THUJA if _site.chance(0.5) else TreeSpecies.Id.BUSH
			_site.add_plant(species, _site.plot.to_world(at), _site.between(0.3, 0.45))


func _add_back_garden() -> void:
	var from: float = _site.house.end.y + 1.0
	var depth: float = _site.area.end.y - from
	if depth < 3.0:
		return
	var size: float = depth * _site.area.size.x
	_furnish_garden(from, depth)
	for _tree: int in clampi(int(size / 90.0 * _site.between(0.5, 1.6)), 0, 7):
		var place: Vector2 = _garden_spot(from, depth)
		var choice: float = _site.between(0.0, 1.0)
		if choice < 0.7:
			_site.try_plant(TreeSpecies.Id.FRUIT, place, _site.between(0.65, 1.05))
		elif choice < 0.82:
			_site.try_plant(TreeSpecies.Id.BIRCH, place, _site.between(0.5, 0.8))
		elif choice < 0.92:
			_site.try_plant(TreeSpecies.Id.LINDEN, place, _site.between(0.45, 0.65))
		else:
			_site.try_plant(TreeSpecies.Id.SPRUCE, place, _site.between(0.35, 0.6))
	for _shrub: int in clampi(int(size / 32.0), 1, 14):
		_site.try_plant(_shrub_species(), _garden_spot(from, depth), _site.between(0.55, 0.95))


func _garden_spot(from: float, depth: float) -> Vector2:
	return _site.plot.to_world(Vector2(
		_site.area.position.x + _site.between(0.05, 0.95) * _site.area.size.x,
		from + _site.between(0.08, 0.95) * depth
	))


func _furnish_garden(from: float, depth: float) -> void:
	# Art, Wahrscheinlichkeit, Platzbedarf.
	const CHOICES: Array[Array] = [
		[Plot.Thing.TRAMPOLINE, 0.12, 1.9], [Plot.Thing.SWING, 0.14, 1.8],
		[Plot.Thing.WASHING_LINE, 0.2, 1.5], [Plot.Thing.WOOD_STACK, 0.18, 1.3],
		[Plot.Thing.GREENHOUSE, 0.1, 2.0], [Plot.Thing.SANDBOX, 0.08, 1.1],
	]
	for choice: Array in CHOICES:
		var share: float = choice[1]
		var radius: float = choice[2]
		if not _site.chance(share):
			continue
		for _attempt: int in 4:
			var place: Vector2 = _garden_spot(from, depth)
			if _site.is_free(place, radius):
				_site.add_item(
					choice[0] as Plot.Thing, place,
					_site.plot.along if _site.chance(0.5) else _site.plot.inward, radius
				)
				break
	if depth > 8.0 and _site.chance(0.3):
		_dig_vegetable_beds(from, depth)


func _dig_vegetable_beds(from: float, depth: float) -> void:
	const BED: Vector2 = Vector2(1.2, 3.6)
	var corner: Vector2 = Vector2(
		_site.area.position.x + _site.between(0.15, 0.6) * _site.area.size.x,
		from + depth * _site.between(0.4, 0.6)
	)
	for bed: int in 3:
		var start: Vector2 = corner + Vector2(bed * (BED.x + 0.5), 0.0)
		var center: Vector2 = _site.plot.to_world(start + BED * 0.5)
		if _site.is_free(center, 1.7) and _site.add_rect(start, start + BED, Plot.Paving.BED) != null:
			for row: int in 5:
				_site.add_plant(
					TreeSpecies.Id.BUSH, _site.plot.to_world(start + Vector2(BED.x * 0.5, 0.45 + row * 0.68)),
					_site.between(0.13, 0.22)
				)
