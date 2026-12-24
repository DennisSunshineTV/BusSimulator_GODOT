class_name RoadGrader
extends RefCounted
## Formt Dämme und Einschnitte: im Straßenbereich genau, daneben auslaufend. Das Raster ist in
## Streifen geteilt, die sich auf alle Rechenkerne verteilen.


## Zeilen des Rasters, die ein Thread für sich bearbeitet. Eigene Zahlenfelder je Streifen, denn
## gemeinsame Felder und jeder Zugriff auf Objekte bremsen die Threads gegenseitig.
class Band:
	extends RefCounted
	## Strecken aus je [constant _VALUES] Werten: Anfang, Ende, halbe Breite des ebenen Teils und
	## Reichweite. Bei Einschnitten steht an letzter Stelle die Tiefe.
	var banks: PackedFloat32Array = []
	var road_cuts: PackedFloat32Array = []
	var path_cuts: PackedFloat32Array = []
	## Wege unter Brücken; sie dürfen auch den Damm der Straße darüber abgraben.
	var passage_cuts: PackedFloat32Array = []
	var heights: PackedFloat32Array
	var blends: PackedFloat32Array
	var beds: PackedByteArray


## Wie eine Strecke mit dem Damm befahrbarer Straßen umgeht: Sie beansprucht ihn selbst, lässt ihn
## stehen oder gräbt ihn ab.
enum Claim { TAKES, RESPECTS, IGNORES }

## Gelände liegt unter der Fahrbahn, damit es nie durch die Straßendecke stößt.
const _ROAD_BED_DEPTH: float = 0.25
const _CORE_MARGIN: float = 3.0
const _SLOPE_WIDTH: float = 12.0
const _PATH_SLOPE_WIDTH: float = 5.0
const _CORE_WEIGHT: float = 1000.0
const _BRIDGE_CLEARANCE: float = 0.5
const _JUNCTION_CORE: float = 4.5
const _JUNCTION_REACH: float = 14.0
const _BAND_ROWS: int = 12
const _VALUES: int = 8

## Geländehöhen, wie stark sie angeglichen sind (1 im Straßenbereich) und 1 unter befahrbaren
## Straßen; deren Damm darf kein Weg angraben.
var heights: PackedFloat32Array = []
var blends: PackedFloat32Array = []
var beds: PackedByteArray = []
## Mittellinie und halbe Breite je Punkt für jeden Abschnitt.
var lines: Array[PackedVector3Array] = []
var halves: Array[PackedFloat32Array] = []

var _raster: Raster
var _segments: Array[RoadSegment]
var _bands: Array[Band] = []
## Brücken mit den Höhen an beiden Enden jeder Strecke.
var _bridges: EdgeIndex = EdgeIndex.new()
var _bridge_heights: PackedVector2Array = []


func _init(raster: Raster, segments: Array[RoadSegment]) -> void:
	_raster = raster
	_segments = segments
	lines.resize(segments.size())
	halves.resize(segments.size())
	_in_parallel(_trace, segments.size())


func grade(levels: PackedFloat32Array, junctions: Array[RoadJunction]) -> void:
	var cells: int = _BAND_ROWS * _raster.size.x
	for number: int in ceili(_raster.size.y / float(_BAND_ROWS)):
		var band: Band = Band.new()
		band.heights = levels.slice(number * cells, (number + 1) * cells)
		_bands.append(band)
	for number: int in _segments.size():
		if _segments[number].bridge and _segments[number].is_drivable():
			_note_bridge(number)
	for number: int in _segments.size():
		if not _segments[number].bridge:
			_bank_up(number)
		_dig_out(number)
	for junction: RoadJunction in junctions:
		for point: Vector3 in junction.outline:
			for band: Band in _bands_near(junction.center, point, _JUNCTION_REACH):
				_store(band.banks, junction.center, point, _JUNCTION_CORE, _JUNCTION_REACH)
	_in_parallel(_grade_band, _bands.size())
	for band: Band in _bands:
		heights.append_array(band.heights)
		blends.append_array(band.blends)
		beds.append_array(band.beds)
	_bands.clear()


static func _in_parallel(work: Callable, count: int) -> void:
	WorkerThreadPool.wait_for_group_task_completion(
		WorkerThreadPool.add_group_task(work, count, -1, true)
	)


## Wege enden sichtbar schon vor der Straße, in die sie münden; nur bis dorthin formen sie das
## Gelände.
func _trace(number: int) -> void:
	var segment: RoadSegment = _segments[number]
	if segment.is_drivable():
		lines[number] = segment.points
		halves[number] = segment.halves()
		return
	lines[number] = RoadGeometry.create(segment).points
	var flat: PackedFloat32Array = []
	flat.resize(lines[number].size())
	flat.fill(segment.width * 0.5)
	halves[number] = flat


func _bank_up(number: int) -> void:
	var segment: RoadSegment = _segments[number]
	var beside: float = 1.0
	var slope: float = _PATH_SLOPE_WIDTH
	if segment.is_drivable():
		beside = maxf(segment.sidewalk_left, segment.sidewalk_right) + _CORE_MARGIN
		slope = _SLOPE_WIDTH
	var line: PackedVector3Array = lines[number]
	for index: int in range(1, line.size()):
		var core: float = maxf(halves[number][index - 1], halves[number][index]) + beside
		for band: Band in _bands_near(line[index - 1], line[index], core + slope):
			_store(band.banks, line[index - 1], line[index], core, core + slope)


## Neben Brücken treffen hohe Dämme auf tiefer liegende Straßen. Die untere Straße bleibt in jedem
## Fall frei, ebenso die Brückenfahrbahn an den Widerlagern.
func _dig_out(number: int) -> void:
	var segment: RoadSegment = _segments[number]
	var depth: float = _BRIDGE_CLEARANCE if segment.bridge else _ROAD_BED_DEPTH * 0.6
	var line: PackedVector3Array = lines[number]
	for index: int in range(1, line.size()):
		var half: float = maxf(halves[number][index - 1], halves[number][index])
		var is_passage: bool = (
			not segment.is_drivable() and _is_under_bridge(line[index - 1], line[index], half)
		)
		for band: Band in _bands_near(line[index - 1], line[index], half + _raster.step * 2.0):
			var cuts: PackedFloat32Array = band.path_cuts
			if segment.is_drivable():
				cuts = band.road_cuts
			elif is_passage:
				cuts = band.passage_cuts
			_store(cuts, line[index - 1], line[index], half, depth)


func _note_bridge(number: int) -> void:
	var line: PackedVector3Array = lines[number]
	for index: int in range(1, line.size()):
		_bridges.add(_flat(line[index - 1]), _flat(line[index]), number)
		_bridge_heights.append(Vector2(line[index - 1].y, line[index].y))


func _is_under_bridge(from: Vector3, to: Vector3, half: float) -> bool:
	const MARGIN: float = 5.0
	const HEADROOM: float = 1.8
	var a: Vector2 = _flat(from)
	var b: Vector2 = _flat(to)
	for edge: int in _bridges.near(a, MARGIN * 2.0):
		if minf(_bridge_heights[edge].x, _bridge_heights[edge].y) < maxf(from.y, to.y) + HEADROOM:
			continue
		var closest: PackedVector2Array = Geometry2D.get_closest_points_between_segments(
			a, b, _bridges.starts[edge], _bridges.ends[edge]
		)
		var bridge: RoadSegment = _segments[_bridges.owners[edge]]
		if closest[0].distance_to(closest[1]) < bridge.width * 0.5 + half + MARGIN:
			return true
	return false


static func _flat(place: Vector3) -> Vector2:
	return Vector2(place.x, place.z)


static func _store(target: PackedFloat32Array, from: Vector3, to: Vector3, half: float, last: float) -> void:
	target.append_array([from.x, from.y, from.z, to.x, to.y, to.z, half, last])


func _bands_near(from: Vector3, to: Vector3, reach: float) -> Array[Band]:
	var height: float = _raster.step * _BAND_ROWS
	var first: int = floori((minf(from.z, to.z) - reach - _raster.origin.y) / height)
	var last: int = floori((maxf(from.z, to.z) + reach - _raster.origin.y) / height)
	return _bands.slice(clampi(first, 0, _bands.size()), clampi(last + 1, 0, _bands.size()))


func _grade_band(number: int) -> void:
	var band: Band = _bands[number]
	var grid: Raster = Raster.new(Rect2(), _raster.step)
	grid.origin = _raster.origin + Vector2(0.0, number * _BAND_ROWS * _raster.step)
	grid.size = Vector2i(_raster.size.x, mini(_BAND_ROWS, _raster.size.y - number * _BAND_ROWS))
	_level(band, grid)
	band.beds.resize(band.heights.size())
	_uncover(band, grid, band.road_cuts, Claim.TAKES)
	_uncover(band, grid, band.path_cuts, Claim.RESPECTS)
	_uncover(band, grid, band.passage_cuts, Claim.IGNORES)


## Mittelt die Höhen aller Strecken, die in den Streifen reichen.
static func _level(band: Band, grid: Raster) -> void:
	var banks: PackedFloat32Array = band.banks
	var levels: PackedFloat32Array = band.heights
	var count: int = levels.size()
	var columns: int = grid.size.x
	var step: float = grid.step
	var weights: PackedFloat32Array = []
	var sums: PackedFloat32Array = []
	var shares: PackedFloat32Array = []
	weights.resize(count)
	sums.resize(count)
	shares.resize(count)
	for bank: int in range(0, banks.size(), _VALUES):
		var a: Vector2 = Vector2(banks[bank], banks[bank + 2])
		var direction: Vector2 = Vector2(banks[bank + 3], banks[bank + 5]) - a
		var base: float = banks[bank + 1]
		var rise: float = banks[bank + 4] - base
		var core: float = banks[bank + 6]
		var reach: float = banks[bank + 7]
		var inverse: float = 1.0 / maxf(direction.length_squared(), 0.000001)
		var cells: Rect2i = grid.cells_near(a, a + direction, reach)
		var corner: Vector2 = grid.position_of(cells.position.x, cells.position.y) - a
		for row: int in cells.size.y:
			var offset: Vector2 = corner + Vector2(0.0, row * step)
			var first: int = (cells.position.y + row) * columns + cells.position.x
			for cell: int in range(first, first + cells.size.x):
				var along: float = clampf(offset.dot(direction) * inverse, 0.0, 1.0)
				var distance: float = (offset - direction * along).length()
				offset.x += step
				if distance > reach:
					continue
				var blend: float = 1.0 - smoothstep(core, reach, distance)
				# Nahe Straßen dominieren, sonst zieht eine Nachbarstraße das Planum schief.
				var weight: float = _CORE_WEIGHT / (1.0 + distance * distance) if distance < core else blend
				weights[cell] += weight
				sums[cell] += weight * (base + rise * along)
				shares[cell] = maxf(shares[cell], blend)
	for cell: int in count:
		if weights[cell] > 0.0:
			levels[cell] = lerpf(levels[cell], sums[cell] / weights[cell] - _ROAD_BED_DEPTH, shares[cell])
	band.heights = levels
	band.blends = shares


## Senkt das Gelände unter die Strecken.
static func _uncover(band: Band, grid: Raster, cuts: PackedFloat32Array, claim: Claim) -> void:
	const BED_MARGIN: float = 1.0
	var levels: PackedFloat32Array = band.heights
	var is_bed: PackedByteArray = band.beds
	var columns: int = grid.size.x
	var step: float = grid.step
	# Auch die Rasterpunkte erfassen, zwischen denen der Fahrbahnrand interpoliert.
	var margin: float = step * 1.5
	for cut: int in range(0, cuts.size(), _VALUES):
		var a: Vector2 = Vector2(cuts[cut], cuts[cut + 2])
		var direction: Vector2 = Vector2(cuts[cut + 3], cuts[cut + 5]) - a
		var base: float = cuts[cut + 1]
		var rise: float = cuts[cut + 4] - base
		var half: float = cuts[cut + 6]
		var depth: float = cuts[cut + 7]
		var inverse: float = 1.0 / maxf(direction.length_squared(), 0.000001)
		var cells: Rect2i = grid.cells_near(a, a + direction, half + margin)
		var corner: Vector2 = grid.position_of(cells.position.x, cells.position.y) - a
		for row: int in cells.size.y:
			var offset: Vector2 = corner + Vector2(0.0, row * step)
			var first: int = (cells.position.y + row) * columns + cells.position.x
			for cell: int in range(first, first + cells.size.x):
				var along: float = clampf(offset.dot(direction) * inverse, 0.0, 1.0)
				var distance: float = (offset - direction * along).length()
				offset.x += step
				if distance > half + margin or (claim == Claim.RESPECTS and is_bed[cell] != 0):
					continue
				if claim == Claim.TAKES and distance < half + BED_MARGIN:
					is_bed[cell] = 1
				levels[cell] = minf(levels[cell], base + rise * along - depth)
	band.heights = levels
	band.beds = is_bed
