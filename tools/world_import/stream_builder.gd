class_name StreamBuilder
extends RefCounted
## Gibt Bächen ein stetes Gefälle und gräbt ihr Bett ins Gelände.
##
## Das Höhenmodell kennt schmale Bäche kaum; ohne Eingriff liefen sie bergauf. Danach enthalten
## die Punkte jedes Bachs die Höhe des Wasserspiegels.

## So weit liegt der Wasserspiegel unter dem Gelände daneben.
const _SUNK: float = 0.55
## Tiefer schneidet ein Bach möglichst nicht ein; eher steigt er unmerklich an.
const _DEEPEST: float = 1.15
const _STEEPEST_RISE: float = 0.02
const _SPACING: float = 6.0
## Breite der Senke auf jeder Seite.
const _VALLEY: float = 9.0
const _YARD: int = -1
## So tief liegt das grobe Gelände unter dem Wasserspiegel.
const _BED: float = 0.25

var _ground: GroundBuilder
var _roads: Array[RoadSegment]
var _yards: Array[YardData]
var _buildings: Array[BuildingData]
var _ponds: Array[BasinData]
## Hier verschwindet ein Bach unter Straßen und Höfen.
var _culverts: PackedVector2Array = []
## Straßen mit ihrer Nummer und Ränder der Höfe.
var _road_lines: EdgeIndex = EdgeIndex.new()
## Rasterpunkte unter Brücken; dort fließt ein Bach offen.
var _bridged: Dictionary[int, bool] = {}
## Enden verrohrter Stücke und die Richtung ins Rohr.
var _mouths: Dictionary[Vector2i, Vector2] = {}
## Wasserspiegel an Punkten, die sich Bäche teilen.
var _levels: Dictionary[Vector2i, float] = {}


func _init(
	ground: GroundBuilder, roads: Array[RoadSegment], yards: Array[YardData], buildings: Array[BuildingData],
	basins: Array[BasinData]
) -> void:
	_ground = ground
	_roads = roads
	_yards = yards
	_buildings = buildings
	for building: BuildingData in buildings:
		building.update_bounds()
	_ponds = basins.filter(func(basin: BasinData) -> bool: return basin.kind == BasinData.Kind.POND)
	for yard: YardData in yards:
		for index: int in yard.outline.size():
			_road_lines.add(yard.outline[index - 1], yard.outline[index], _YARD)
	for number: int in roads.size():
		var road: RoadSegment = roads[number]
		for index: int in range(1, road.points.size()):
			var a: Vector2 = Vector2(road.points[index - 1].x, road.points[index - 1].z)
			var b: Vector2 = Vector2(road.points[index].x, road.points[index].z)
			if not road.bridge:
				_road_lines.add(a, b, number)
				continue
			ground.raster.visit_near_line(
				a, b, road.widest() * 0.5 + 2.5, func(cell: int, _distance: float, _along: float) -> void:
					if not ground.is_road_level(cell):
						_bridged[cell] = true
			)


## [param tunnels] sind verrohrte Stücke zwischen offenen Bächen.
func settle(streams: Array[LinearFeature], tunnels: Array[PackedVector2Array]) -> void:
	const MOST_PASSES: int = 8
	for tunnel: PackedVector2Array in tunnels:
		_mouths[_key(tunnel[0])] = (tunnel[1] - tunnel[0]).normalized()
		_mouths[_key(tunnel[-1])] = (tunnel[-2] - tunnel[-1]).normalized()
	for stream: LinearFeature in streams:
		stream.points = _densified(stream.points)
		_move_aside(stream)
	for _pass: int in MOST_PASSES:
		var is_settled: bool = true
		for stream: LinearFeature in streams:
			is_settled = not _lower(stream) and is_settled
		for tunnel: PackedVector2Array in tunnels:
			var level: float = minf(
				_levels.get(_key(tunnel[0]), INF) as float, _levels.get(_key(tunnel[-1]), INF) as float
			)
			if level < INF:
				_levels[_key(tunnel[-1])] = level
		if is_settled:
			break
	for stream: LinearFeature in streams:
		stream.is_piped_before = _mouths.has(_key(Vector2(stream.points[0].x, stream.points[0].z)))
		stream.is_piped_after = _mouths.has(_key(Vector2(stream.points[-1].x, stream.points[-1].z)))
	_carve(streams)


static func _key(place: Vector2) -> Vector2i:
	return Vector2i((place * 10.0).round())


static func _densified(points: PackedVector3Array) -> PackedVector3Array:
	var result: PackedVector3Array = [points[0]]
	for index: int in range(1, points.size()):
		var parts: int = maxi(1, ceili(points[index - 1].distance_to(points[index]) / _SPACING))
		for part: int in parts:
			result.append(points[index - 1].lerp(points[index], (part + 1) / float(parts)))
	return result


## Rückt den Bach von Wegen ab, an denen er entlangläuft; gekreuzte Wege bleiben, wo sie sind.
func _move_aside(stream: LinearFeature) -> void:
	const PASSES: int = 3
	const CROSSING_REACH: float = 10.0
	const VERGE: float = 0.6
	const BANK: float = 2.2
	var crossings: PackedVector2Array = _crossings(stream)
	_culverts.append_array(crossings)
	for _pass: int in PASSES:
		var shifts: PackedVector2Array = []
		for index: int in stream.points.size():
			var place: Vector2 = Vector2(stream.points[index].x, stream.points[index].z)
			var shift: Vector2 = Vector2.ZERO
			var is_fixed: bool = index == 0 or index == stream.points.size() - 1
			for crossing: Vector2 in crossings:
				is_fixed = is_fixed or crossing.distance_to(place) < CROSSING_REACH
			for edge: int in _road_lines.near(place, 12.0) if not is_fixed else PackedInt32Array():
				var room: float = VERGE + stream.width * 0.5 + BANK + _half_width(_road_lines.owners[edge])
				var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
					place, _road_lines.starts[edge], _road_lines.ends[edge]
				)
				var away: Vector2 = place - closest
				if away.length() < room and room - away.length() > shift.length():
					shift = away.normalized() * (room - away.length())
			shifts.append(shift)
		for index: int in range(1, stream.points.size() - 1):
			var eased: Vector2 = shifts[index] * 0.6 + (shifts[index - 1] + shifts[index + 1]) * 0.2
			stream.points[index] += Vector3(eased.x, 0.0, eased.y)


func _half_width(owner: int) -> float:
	if owner == _YARD:
		return 0.8
	var road: RoadSegment = _roads[owner]
	var walk: float = maxf(road.sidewalk_left, road.sidewalk_right) if road.is_drivable() else 0.0
	return road.widest() * 0.5 + walk


func _crossings(stream: LinearFeature) -> PackedVector2Array:
	var result: PackedVector2Array = []
	for index: int in range(1, stream.points.size()):
		var a: Vector2 = Vector2(stream.points[index - 1].x, stream.points[index - 1].z)
		var b: Vector2 = Vector2(stream.points[index].x, stream.points[index].z)
		for edge: int in _road_lines.near(b, _SPACING):
			var hit: Variant = Geometry2D.segment_intersects_segment(
				a, b, _road_lines.starts[edge], _road_lines.ends[edge]
			)
			if hit != null:
				result.append(hit as Vector2)
	return result


## Zieht den Wasserspiegel flussabwärts nach unten. Meldet, ob sich etwas geändert hat.
func _lower(stream: LinearFeature) -> bool:
	const TOLERANCE: float = 0.01
	var is_changed: bool = false
	var level: float = INF
	for index: int in stream.points.size():
		var point: Vector3 = stream.points[index]
		var place: Vector2 = Vector2(point.x, point.z)
		# Unter Straßen gilt der Damm nicht als Ufer.
		if not _ground.is_occupied(place):
			var bank: float = _bank_at(place)
			var highest: float = INF
			if index > 0:
				highest = level + stream.points[index - 1].distance_to(point) * _STEEPEST_RISE
			level = minf(maxf(minf(level, bank - _SUNK), bank - _DEEPEST), highest)
		elif level == INF:
			level = _ground.height_at(place) - _SUNK
		var key: Vector2i = _key(place)
		var known: float = _levels.get(key, INF)
		level = minf(level, known)
		if known - level > TOLERANCE:
			_levels[key] = level
			is_changed = true
		stream.points[index].y = level
	return is_changed


## Geländehöhe am Bach. In einem Teich steht sein Wasser auf dessen Spiegel.
func _bank_at(place: Vector2) -> float:
	for pond: BasinData in _ponds:
		if pond.contains(place):
			return pond.level + _SUNK
	return _ground.height_at(place)


func _carve(streams: Array[LinearFeature]) -> void:
	var lowest: PackedFloat32Array = _ground.heights.duplicate()
	var beds: PackedFloat32Array = _ground.heights.duplicate()
	for stream: LinearFeature in streams:
		var half: float = stream.width * 0.5
		var covered: PackedByteArray = _covered_pieces(stream)
		for index: int in range(1, stream.points.size()):
			var a: Vector3 = stream.points[index - 1]
			var b: Vector3 = stream.points[index]
			_ground.raster.visit_near_line(
				Vector2(a.x, a.z), Vector2(b.x, b.z), half + _VALLEY,
				func(cell: int, distance: float, along: float) -> void:
					var share: float = smoothstep(half + 1.0, half + _VALLEY, distance)
					var valley: float = lerpf(
						lerpf(a.y, b.y, along) + _SUNK * 0.6, _ground.heights[cell], share
					)
					lowest[cell] = minf(lowest[cell], valley)
			)
			if covered[index] == 0:
				_dig_bed(a, b, half + 0.4, beds)
	for pond: BasinData in _ponds:
		_keep_banks(pond, lowest, beds)
	for cell: int in lowest.size():
		# Wege behalten ihren Boden; nur das Bett selbst reicht bis unter ihren Rand.
		var is_free: bool = _ground.ground[cell] & WorldData.OCCUPIED_BIT == 0 or _bridged.has(cell)
		var height: float = minf(beds[cell], lowest[cell]) if is_free else beds[cell]
		if height < _ground.heights[cell] and _may_dig(cell, is_free):
			_ground.heights[cell] = height


## Welche Stücke unter einem Haus liegen. Ein einzelnes offenes Stück dazwischen oder am Ende wäre
## nur ein Loch im Boden und bleibt auch zu.
func _covered_pieces(stream: LinearFeature) -> PackedByteArray:
	var result: PackedByteArray = [1]
	for index: int in range(1, stream.points.size()):
		result.append(1 if _is_under_house((stream.points[index - 1] + stream.points[index]) * 0.5) else 0)
	result.append(1)
	for index: int in range(1, stream.points.size()):
		if result[index - 1] == 1 and result[index + 1] == 1 and stream.points.size() > 2:
			result[index] = 1
	return result


## Neben einem Teich reicht die Senke nur bis auf dessen Ufer, sonst liefe er aus. Wo ein Bach viel
## tiefer weiterfließt, verlässt er den Teich durch ein Rohr im Damm.
func _keep_banks(pond: BasinData, lowest: PackedFloat32Array, beds: PackedFloat32Array) -> void:
	const CREST: float = 4.0
	const FREEBOARD: float = 0.3
	const DEEPEST_OUTLET: float = 0.35
	for grown: PackedVector2Array in Polygons.offset(pond.outline, CREST):
		for cell: int in _ground.raster.cells_in(grown):
			var columns: int = _ground.raster.size.x
			var place: Vector2 = _ground.raster.position_of(cell % columns, floori(cell / float(columns)))
			if pond.contains(place):
				beds[cell] = _ground.heights[cell]
				continue
			lowest[cell] = maxf(lowest[cell], pond.level + FREEBOARD)
			if beds[cell] < pond.level - DEEPEST_OUTLET:
				beds[cell] = maxf(beds[cell], minf(_ground.heights[cell], pond.level + FREEBOARD))


## Mühlbäche verschwinden unter dem Gebäude, durch das sie laufen.
func _is_under_house(place: Vector3) -> bool:
	const WALL_GAP: float = 2.0
	return _is_by_house(Vector2(place.x, place.z), WALL_GAP)


func _is_by_house(place: Vector2, gap: float) -> bool:
	for building: BuildingData in _buildings:
		if not building.bounds.grow(gap).has_point(place):
			continue
		if Polygons.contains(building.footprint, place):
			return true
		for index: int in building.footprint.size():
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
				place, building.footprint[index - 1], building.footprint[index]
			)
			if closest.distance_to(place) < gap:
				return true
	return false


## Überall außer an Durchlässen, Höfen und Häusern. Neben Straßen reicht die Böschung einfach
## tiefer hinab.
func _may_dig(cell: int, is_free: bool) -> bool:
	const EMBANKMENT: float = 7.0
	const WALL_GAP: float = 3.0
	var columns: int = _ground.raster.size.x
	var place: Vector2 = _ground.raster.position_of(cell % columns, floori(cell / float(columns)))
	for mouth: Vector2i in _mouths:
		var beyond: Vector2 = place - Vector2(mouth) * 0.1
		if beyond.length() < EMBANKMENT and beyond.dot(_mouths[mouth]) > 0.6:
			return false
	if is_free:
		return true
	for culvert: Vector2 in _culverts:
		if culvert.distance_to(place) < EMBANKMENT:
			return false
	for yard: YardData in _yards:
		if yard.bounds.has_point(place) and Polygons.contains(yard.outline, place):
			return false
	return not _is_by_house(place, WALL_GAP)


## Senkt alle Rasterpunkte, deren Dreiecke unter dem Wasser liegen.
func _dig_bed(a: Vector3, b: Vector3, reach: float, lowest: PackedFloat32Array) -> void:
	const STEP: float = 0.8
	var side: Vector3 = (b - a).cross(Vector3.UP)
	side.y = 0.0
	side = side.normalized() * reach
	var count: int = maxi(1, ceili(a.distance_to(b) / STEP))
	for number: int in count + 1:
		var middle: Vector3 = a.lerp(b, number / float(count))
		for across: float in [-1.0, 0.0, 1.0] as Array[float]:
			var place: Vector3 = middle + side * across
			for cell: int in _ground.triangle_at(Vector2(place.x, place.z)):
				lowest[cell] = minf(lowest[cell], middle.y - _BED)
