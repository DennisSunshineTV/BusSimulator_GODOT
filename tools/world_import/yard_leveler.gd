class_name YardLeveler
extends RefCounted
## Ebnet das Gelände unter Höfen ein. Große Gebäude stehen möglichst waagerecht; die Neigung bleibt
## befahrbar, und an Straßen und am Rand schließt die Fläche an ihre Umgebung an.

## Größte Neigung auf dem Hof und an der Böschung daneben.
const _YARD_SLOPE: float = 0.075
const _BANK_SLOPE: float = 0.45
## Um so viel reicht die eingeebnete Fläche über den Hof hinaus.
const _RIM: float = 2.0
## Am Sportplatz bis zum nächsten Rasterpunkt, damit kein Dreieck des Geländes in den Platz kippt.
## Der Zaun steht ohnehin in der Ebene des Platzes.
const _COURT_RIM: float = 5.8
## Breite der Böschung.
const _BANK: float = 14.0
const _LEAST_PAD_AREA: float = 180.0
const _FAR: float = 1.0e9

var _ground: GroundBuilder
var _raster: Raster
var _heights: PackedFloat32Array
## Veränderliche Rasterpunkte in aufsteigender Reihenfolge.
var _open: PackedInt32Array = []
## Erlaubter Höhenunterschied zum Nachbarpunkt.
var _rise: PackedFloat32Array = []


func _init(ground: GroundBuilder) -> void:
	_ground = ground
	_raster = ground.raster
	_heights = ground.heights


func level(yards: Array[YardData], buildings: Array[BuildingData]) -> void:
	_flatten_courts(yards.filter(
		func(yard: YardData) -> bool: return yard.kind == WorldTypes.YardKind.SPORTS
	))
	_collect(yards)
	var pads: Dictionary[int, float] = _place_pads(buildings)
	for cell: int in pads:
		_heights[cell] = pads[cell]
	_relax(30, pads)
	_limit_slopes()
	_relax(4, {})
	_close_border()


## Sportplätze sind eben. Liegen Plätze dicht beieinander, teilen sie sich eine Fläche; für eine
## Böschung dazwischen ist das Raster zu grob. Erst weiter entfernte stehen auf eigenen Terrassen.
func _flatten_courts(courts: Array[YardData]) -> void:
	const HIGHEST_STEP: float = 4.0
	var areas: Array[PackedInt32Array] = []
	var outlines: Array[PackedVector2Array] = []
	var levels: PackedFloat32Array = []
	for court: YardData in courts:
		outlines.append(Geometry2D.offset_polygon(court.outline, _COURT_RIM)[0])
		areas.append(_raster.cells_in(outlines[-1]))
		levels.append(_mean_height(areas[-1]))
	var open: Array = range(courts.size())
	while not open.is_empty():
		var group: Array[int] = [open.pop_front()]
		var cells: PackedInt32Array = []
		# Auch über Nachbarn hinweg: Drei Plätze in einer Reihe liegen auf einer Höhe.
		while not group.is_empty():
			var court: int = group.pop_back()
			cells.append_array(areas[court])
			for other: int in open.duplicate():
				if (
					absf(levels[other] - levels[court]) < HIGHEST_STEP
					and not Geometry2D.intersect_polygons(outlines[court], outlines[other]).is_empty()
				):
					open.erase(other)
					group.append(other)
		_flatten(cells)


func _mean_height(cells: PackedInt32Array) -> float:
	var sum: float = 0.0
	for cell: int in cells:
		sum += _heights[cell]
	return sum / maxi(cells.size(), 1)


## Legt alle Rasterpunkte in die ausgleichende Ebene; sie darf nur wenig geneigt sein.
func _flatten(cells: PackedInt32Array) -> void:
	const COURT_SLOPE: float = 0.015
	var usual: float = _mean_height(cells)
	var middle: Vector2 = Vector2.ZERO
	for cell: int in cells:
		middle += _place_of(cell) / cells.size()
	var spread: Vector3 = Vector3.ZERO
	var lean: Vector2 = Vector2.ZERO
	for cell: int in cells:
		var from: Vector2 = _place_of(cell) - middle
		spread += Vector3(from.x * from.x, from.x * from.y, from.y * from.y)
		lean += from * (_heights[cell] - usual)
	var scale: float = spread.x * spread.z - spread.y * spread.y
	if absf(scale) < 0.001:
		return
	var slope: Vector2 = Vector2(
		lean.x * spread.z - lean.y * spread.y, lean.y * spread.x - lean.x * spread.y
	) / scale
	slope = slope.limit_length(COURT_SLOPE)
	for cell: int in cells:
		if not _ground.is_road_level(cell):
			_heights[cell] = usual + slope.dot(_place_of(cell) - middle)


func _place_of(cell: int) -> Vector2:
	return _raster.position_of(cell % _raster.size.x, floori(cell / float(_raster.size.x)))


func _collect(yards: Array[YardData]) -> void:
	const BANK: int = 1
	const YARD: int = 2
	const COURT: int = 3
	var kind: PackedByteArray = []
	kind.resize(_heights.size())
	for yard: YardData in yards:
		for grown: PackedVector2Array in Geometry2D.offset_polygon(yard.outline, _BANK):
			for cell: int in _raster.cells_in(grown):
				kind[cell] = BANK
	for yard: YardData in yards:
		var is_court: bool = yard.kind == WorldTypes.YardKind.SPORTS
		for grown: PackedVector2Array in Geometry2D.offset_polygon(
			yard.outline, _COURT_RIM if is_court else _RIM
		):
			_raster.fill_polygon(kind, grown, [], COURT if is_court else YARD)
	_rise.resize(_heights.size())
	var width: int = _raster.size.x
	for cell: int in range(width + 1, _heights.size() - width - 1):
		var column: int = cell % width
		if kind[cell] == 0 or kind[cell] == COURT or column == 0 or column == width - 1:
			continue
		if _ground.is_road_level(cell):
			continue
		_open.append(cell)
		_rise[cell] = (_YARD_SLOPE if kind[cell] == YARD else _BANK_SLOPE) * _raster.step


## Wunschhöhe unter jedem größeren Gebäude: die mittlere Höhe ringsum.
func _place_pads(buildings: Array[BuildingData]) -> Dictionary[int, float]:
	var pads: Dictionary[int, float] = {}
	for building: BuildingData in buildings:
		if Polygons.area(building.footprint) < _LEAST_PAD_AREA:
			continue
		var height: float = _level_around(building.footprint)
		for grown: PackedVector2Array in Geometry2D.offset_polygon(building.footprint, 3.0):
			for cell: int in _raster.cells_in(grown):
				if _rise[cell] > 0.0:
					pads[cell] = height
	return pads


func _level_around(footprint: PackedVector2Array) -> float:
	const GAP: float = 10.0
	const SPACING: float = 6.0
	var samples: PackedFloat32Array = []
	for ring: PackedVector2Array in Geometry2D.offset_polygon(footprint, GAP):
		for index: int in ring.size():
			var length: float = ring[index - 1].distance_to(ring[index])
			for step: int in maxi(1, roundi(length / SPACING)):
				samples.append(_ground.height_at(ring[index - 1].move_toward(ring[index], step * SPACING)))
	samples.sort()
	return samples[floori(samples.size() * 0.5)]


## Glättet durch Mitteln über die Nachbarn; Gebäudeflächen halten an ihrer Höhe fest.
func _relax(rounds: int, pads: Dictionary[int, float]) -> void:
	const RELAXATION: float = 1.5
	const PAD_WEIGHT: float = 0.6
	var width: int = _raster.size.x
	for _round: int in rounds:
		for cell: int in _open:
			var target: float = (
				_heights[cell - 1] + _heights[cell + 1] + _heights[cell - width] + _heights[cell + width]
			) * 0.25
			if pads.has(cell):
				target = lerpf(target, pads[cell], PAD_WEIGHT)
			_heights[cell] += (target - _heights[cell]) * RELAXATION


## Zu steile Stellen werden auf die erlaubte Neigung gebracht: Mittel aus der größten Fläche
## darunter und der kleinsten darüber, begrenzt durch das, was von festen Punkten aus erreichbar
## ist. Liegen zwei Straßen zu weit auseinander, bleibt die geglättete Fläche.
func _limit_slopes() -> void:
	const CONFLICT: float = 0.5
	var fields: Array[PackedFloat32Array] = []
	for field: int in 4:
		var values: PackedFloat32Array = []
		values.resize(_heights.size())
		fields.append(values)
	for cell: int in _heights.size():
		var is_open: bool = _rise[cell] > 0.0
		fields[0][cell] = _heights[cell] if is_open else _FAR
		fields[1][cell] = -_heights[cell] if is_open else _FAR
		fields[2][cell] = _FAR if is_open else _heights[cell]
		fields[3][cell] = _FAR if is_open else -_heights[cell]
	var task: int = WorkerThreadPool.add_group_task(
		func(field: int) -> void: _spread(fields[field]), fields.size()
	)
	WorkerThreadPool.wait_for_group_task_completion(task)
	for cell: int in _open:
		var wanted: float = (fields[0][cell] - fields[1][cell]) * 0.5
		var highest: float = fields[2][cell]
		var lowest: float = -fields[3][cell]
		if lowest <= highest:
			_heights[cell] = clampf(wanted, lowest, highest)
		else:
			_heights[cell] = lerpf(
				(lowest + highest) * 0.5, _heights[cell], smoothstep(0.0, CONFLICT, lowest - highest)
			)


## Größte Fläche unter [param field], die nirgends steiler ist als erlaubt.
func _spread(field: PackedFloat32Array) -> void:
	const DIAGONAL: float = 1.414
	var width: int = _raster.size.x
	for sweep: int in 4:
		var direction: int = 1 if sweep % 2 == 0 else -1
		for step: int in _open.size():
			var cell: int = _open[step] if direction == 1 else _open[-1 - step]
			var rise: float = _rise[cell]
			var side: float = minf(field[cell - direction], field[cell - width * direction]) + rise
			var corner: float = minf(
				field[cell - (width + 1) * direction], field[cell - (width - 1) * direction]
			) + rise * DIAGONAL
			field[cell] = minf(field[cell], minf(side, corner))


## Der äußerste Rasterrand hat keine Nachbarn zum Glätten und übernimmt die Höhe daneben.
func _close_border() -> void:
	var width: int = _raster.size.x
	for cell: int in _open:
		var column: int = cell % width
		if column == 1:
			_heights[cell - 1] = _heights[cell]
		elif column == width - 2:
			_heights[cell + 1] = _heights[cell]
