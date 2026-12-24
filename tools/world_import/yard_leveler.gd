class_name YardLeveler
extends RefCounted
## Ebnet das Gelände unter Höfen ein. Große Gebäude stehen möglichst waagerecht; die Neigung bleibt
## befahrbar, und an Straßen und am Rand schließt die Fläche an ihre Umgebung an.

## Größte Neigung auf dem Hof und an der Böschung daneben.
const _YARD_SLOPE: float = 0.075
const _BANK_SLOPE: float = 0.45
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
	_collect(yards)
	var pads: Dictionary[int, float] = _place_pads(buildings)
	for cell: int in pads:
		_heights[cell] = pads[cell]
	_relax(30, pads)
	_limit_slopes()
	_relax(4, {})
	_close_border()


func _collect(yards: Array[YardData]) -> void:
	const RIM: float = 2.0
	var kind: PackedByteArray = []
	kind.resize(_heights.size())
	for yard: YardData in yards:
		for grown: PackedVector2Array in Geometry2D.offset_polygon(yard.outline, _BANK):
			for cell: int in _raster.cells_in(grown):
				kind[cell] = maxi(kind[cell], 1)
	for yard: YardData in yards:
		for grown: PackedVector2Array in Geometry2D.offset_polygon(yard.outline, RIM):
			_raster.fill_polygon(kind, grown, [], 2)
	_rise.resize(_heights.size())
	var width: int = _raster.size.x
	for cell: int in range(width + 1, _heights.size() - width - 1):
		var column: int = cell % width
		if kind[cell] == 0 or column == 0 or column == width - 1 or _ground.is_road_level(cell):
			continue
		_open.append(cell)
		_rise[cell] = (_YARD_SLOPE if kind[cell] == 2 else _BANK_SLOPE) * _raster.step


## Wunschhöhe unter jedem größeren Gebäude: die mittlere Höhe ringsum.
func _place_pads(buildings: Array[BuildingData]) -> Dictionary[int, float]:
	var pads: Dictionary[int, float] = {}
	for building: BuildingData in buildings:
		if YardPlanner.area_of(building.footprint) < _LEAST_PAD_AREA:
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
