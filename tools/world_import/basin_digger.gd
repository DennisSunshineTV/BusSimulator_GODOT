class_name BasinDigger
extends RefCounted
## Formt das Gelände um stehende Gewässer: Teiche erhalten ein Bett mit Ufer und Damm, Klärbecken
## einen ebenen Platz und Rückhaltebecken eine grüne Mulde.
##
## Das Höhenmodell kennt sie kaum; ohne Eingriff läge der Spiegel unter dem Hang.

## Ebener Streifen um ein Klärbecken.
const TANK_RIM: float = 2.6
## So weit reichen Böschung und Damm höchstens.
const _REACH: float = 28.0
const _SLOPE: float = 0.42
## Höhe des Ufers über dem Wasserspiegel und Breite der Dammkrone.
const _FREEBOARD: float = 0.45
const _CREST: float = 2.5
## So hoch darf der Damm auf der Talseite werden: kleine Teiche am Hang mehr, Seen kaum.
const _HIGHEST_DAM: float = 1.2
const _HIGHEST_LAKE_DAM: float = 0.6
const _LAKE_AREA: float = 3000.0
## Höhe der Beckenwand über dem Boden, des Wassers unter ihrer Krone.
const _WALL: float = 1.1
const _WALL_FREE: float = 0.35

var _basins: Array[BasinData]
var _ground: GroundBuilder
var _raster: Raster


func _init(ground: GroundBuilder, basins: Array[BasinData]) -> void:
	_ground = ground
	_raster = ground.raster
	_basins = basins


## Formt das Gelände und nimmt Teiche aus der Liste, für die kein Platz ist. Straßen, Höfe und
## Häuser bleiben, wie sie sind.
func dig() -> void:
	for group: Array in _tank_groups():
		_level_tanks(group)
	var ponds: Array[BasinData] = _basins.filter(
		func(basin: BasinData) -> bool: return basin.kind == BasinData.Kind.POND
	)
	for basin: BasinData in _basins:
		if basin.kind == BasinData.Kind.HOLLOW:
			_dig_hollow(basin)
	for pond: BasinData in ponds:
		pond.level = _level_of(pond)
	# Erst abtragen, dann Dämme schütten: Zwischen zwei Teichen zählt der Damm.
	for pond: BasinData in ponds:
		_visit(pond, _cut_bank)
	for pond: BasinData in ponds:
		_visit(pond, _raise_dam)
	for pond: BasinData in ponds:
		_visit(pond, _dig_pond)
	for pond: BasinData in ponds:
		_sink_shore(pond)
	for pond: BasinData in ponds:
		if not _holds_water(pond):
			_basins.erase(pond)
			_raster.fill_polygon(_ground.ground, pond.outline, [], WorldTypes.Ground.LAWN)


## Wasserspiegel nach der Höhe des Ufers. In Gruben mit hohen Wänden zählt die offene Seite.
func _level_of(pond: BasinData) -> float:
	var dam: float = _HIGHEST_DAM if Polygons.area(pond.outline) < _LAKE_AREA else _HIGHEST_LAKE_DAM
	return minf(_rim_heights(pond, 0.4) - _FREEBOARD * 0.7, _rim_heights(pond, 0.1) + dam - _FREEBOARD)


## Geländehöhe am Rand, unter der der Anteil [param share] liegt.
func _rim_heights(basin: BasinData, share: float) -> float:
	var heights: PackedFloat32Array = []
	for point: Vector2 in basin.outline:
		heights.append(_ground.height_at(point))
	heights.sort()
	return heights[floori(share * (heights.size() - 1))]


## Ruft [param change] mit (Becken, Rasterpunkt, Ort, Abstand vom Rand) für alle veränderlichen
## Rasterpunkte rund um ein Becken auf.
func _visit(basin: BasinData, change: Callable) -> void:
	for grown: PackedVector2Array in Polygons.offset(basin.outline, _REACH):
		for cell: int in _raster.cells_in(grown):
			if _ground.ground[cell] & WorldData.OCCUPIED_BIT != 0 or _ground.is_road_level(cell):
				continue
			var columns: int = _raster.size.x
			var place: Vector2 = _raster.position_of(cell % columns, floori(cell / float(columns)))
			change.call(basin, cell, place, basin.distance_to(place))


func _cut_bank(pond: BasinData, cell: int, _place: Vector2, distance: float) -> void:
	var highest: float = pond.level + _FREEBOARD + _SLOPE * maxf(distance, 0.0)
	_ground.heights[cell] = minf(_ground.heights[cell], highest)


func _raise_dam(pond: BasinData, cell: int, _place: Vector2, distance: float) -> void:
	var lowest: float = pond.level + _FREEBOARD - _SLOPE * maxf(distance - _CREST, 0.0)
	_ground.heights[cell] = maxf(_ground.heights[cell], lowest)


func _dig_pond(pond: BasinData, cell: int, _place: Vector2, distance: float) -> void:
	const SHALLOW: float = 0.35
	const DEEPEST: float = 1.9
	if distance <= 0.0:
		_ground.heights[cell] = pond.level - clampf(SHALLOW - distance * 0.35, SHALLOW, DEEPEST)


## Drückt die Dreiecke des groben Rasters auch zwischen seinen Punkten unter die Uferlinie; die
## Böschung darüber zeichnet das Spiel feiner.
func _sink_shore(pond: BasinData) -> void:
	const PASSES: int = 3
	const SPACING: float = 0.7
	const BELOW: float = 0.14
	const MOST: float = 1.2
	var lowest: PackedFloat32Array = _ground.heights.duplicate()
	var fixed: PackedByteArray = []
	fixed.resize(lowest.size())
	_visit(pond, func(_basin: BasinData, cell: int, _place: Vector2, _distance: float) -> void:
		lowest[cell] -= MOST
	)
	for grown: PackedVector2Array in Polygons.offset(pond.outline, _REACH):
		for cell: int in _raster.cells_in(grown):
			var is_open: bool = _ground.ground[cell] & WorldData.OCCUPIED_BIT == 0
			fixed[cell] = 0 if is_open and not _ground.is_road_level(cell) else 1
	for _pass: int in PASSES:
		for index: int in pond.outline.size():
			var a: Vector2 = pond.outline[index - 1]
			var b: Vector2 = pond.outline[index]
			var steps: int = maxi(1, ceili(a.distance_to(b) / SPACING))
			for step: int in steps:
				var at: Vector2 = a.lerp(b, step / float(steps))
				_ground.lower_to(Vector3(at.x, pond.level - BELOW, at.y), lowest, fixed)


## Zwischen Höfen und Wegen lässt sich ein winziger Teich nicht ausheben; dort bleibt es bei Rasen.
func _holds_water(pond: BasinData) -> bool:
	const LEAST_SHARE: float = 0.9
	const SPACING: float = 1.0
	var wet: int = 0
	var count: int = 0
	for column: int in ceili(pond.bounds.size.x / SPACING):
		for row: int in ceili(pond.bounds.size.y / SPACING):
			var place: Vector2 = pond.bounds.position + Vector2(column, row) * SPACING
			if pond.contains(place):
				count += 1
				wet += 1 if _ground.height_at(place) < pond.level else 0
	return wet > count * LEAST_SHARE


## Grüne Mulde mit fast ebener Sohle; talseitig hält ein niedriger Damm das Wasser zurück.
func _dig_hollow(basin: BasinData) -> void:
	const STEEPEST: float = 0.03
	const DAM_SHARE: float = 0.85
	var depth: float = clampf(sqrt(Polygons.area(basin.outline)) * 0.022, 0.9, 1.7)
	var middle: Vector2 = basin.bounds.get_center()
	var mean: float = 0.0
	var lean: Vector2 = Vector2.ZERO
	var spread: Vector2 = Vector2.ZERO
	var count: int = basin.outline.size()
	for point: Vector2 in basin.outline:
		mean += _ground.height_at(point) / count
	for point: Vector2 in basin.outline:
		var from: Vector2 = point - middle
		lean += from * (_ground.height_at(point) - mean)
		spread += from * from
	var slope: Vector2 = (lean / spread).limit_length(STEEPEST)
	basin.level = mean - depth
	_visit(basin, func(_basin: BasinData, cell: int, place: Vector2, distance: float) -> void:
		var sole: float = basin.level + slope.dot(place - middle)
		var crest: float = sole + depth * DAM_SHARE
		var height: float = _ground.heights[cell]
		if distance > 0.0:
			height = maxf(height, crest - _SLOPE * maxf(distance - _CREST, 0.0))
		else:
			height = maxf(sole, maxf(height, crest) + _SLOPE * distance)
		_ground.heights[cell] = height
	)


## Dicht benachbarte Becken stehen auf demselben Platz.
func _tank_groups() -> Array[Array]:
	const NEAR: float = 7.0
	var open: Array[BasinData] = _basins.filter(
		func(basin: BasinData) -> bool: return basin.kind == BasinData.Kind.TANK
	)
	var groups: Array[Array] = []
	while not open.is_empty():
		var group: Array[BasinData] = [open.pop_back()]
		var next: int = 0
		while next < group.size():
			for other: BasinData in open.duplicate():
				var pair: PackedVector2Array = Polygons.closest_points(group[next].outline, other.outline)
				if pair[0].distance_to(pair[1]) < NEAR:
					open.erase(other)
					group.append(other)
			next += 1
		groups.append(group)
	return groups


## Ebnet den Platz einer Gruppe ein. Liegt daneben eine Straße höher, die bleiben muss, stehen die
## Becken entsprechend höher, damit keine Erde über die Krone reicht.
func _level_tanks(group: Array) -> void:
	const PASSES: int = 2
	const HIGHEST_GROUND: float = 0.75
	const BESIDE: float = 0.5
	var floor_height: float = 0.0
	for tank: BasinData in group:
		floor_height += _rim_heights(tank, 0.5) / group.size()
	var nearest: Dictionary[int, float] = {}
	for tank: BasinData in group:
		_visit(tank, func(_basin: BasinData, cell: int, _place: Vector2, distance: float) -> void:
			nearest[cell] = minf(nearest.get(cell, INF) as float, distance)
		)
	for _pass: int in PASSES:
		for cell: int in nearest:
			var rise: float = _SLOPE * maxf(nearest[cell] - TANK_RIM - _raster.step, 0.0)
			_ground.heights[cell] = clampf(_ground.heights[cell], floor_height - rise, floor_height + rise)
		for tank: BasinData in group:
			var outward: PackedVector2Array = tank.outward()
			for number: int in outward.size():
				var ground: float = _ground.height_at(tank.outline[number] + outward[number] * BESIDE)
				floor_height = maxf(floor_height, ground - HIGHEST_GROUND)
	for tank: BasinData in group:
		tank.level = floor_height + _WALL - _WALL_FREE
