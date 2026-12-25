class_name AccessPlanner
extends RefCounted
## Führt Zufahrten zu Garagen und Toren und einen Weg zur Haustür.

const _DRIVEWAY_WIDTH: float = 3.0
const _PATH_HALF_WIDTH: float = 0.65
const _LEAST_GATE_HALF_WIDTH: float = 0.75

var _site: PlotSite
var _paving: Plot.Paving


func _init(site: PlotSite, paving: Plot.Paving) -> void:
	_site = site
	_paving = paving


## Zufahrten zu Toren und Unterständen, sonst ein Stellplatz neben dem Haus.
func add_driveways() -> void:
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
func add_path() -> void:
	var doors: Array[PlotSite.Opening] = _site.openings_of(_site.house_model, BuildingModel.Opening.DOOR)
	if doors.is_empty():
		return
	var door: PlotSite.Opening = doors[0]
	var paving: Plot.Paving = Plot.Paving.SLABS if _paving == Plot.Paving.GRAVEL else _paving
	if door.out.y < -0.7:
		if door.center.y - _site.front_edge(door.center.x) < 0.4:
			return
		if _site.front_gap() >= PlotDesigner.NARROW_FRONT + 1.0 and _join_driveway(door, paving):
			return
		_site.add_entry(
			door.center + Vector2(-_PATH_HALF_WIDTH, 0.0), door.center + Vector2(_PATH_HALF_WIDTH, 0.0),
			paving
		)
	elif absf(door.out.x) > 0.7:
		# Tür an der Seite: am Haus entlang nach vorn.
		var near: float = door.center.x
		var far: float = door.center.x + signf(door.out.x) * 1.5
		if _site.is_paved(Vector2((near + far) * 0.5, door.center.y)):
			return
		_site.add_entry(
			Vector2(minf(near, far), door.center.y + 0.8), Vector2(maxf(near, far), door.center.y + 0.8),
			paving
		)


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
