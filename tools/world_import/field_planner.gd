class_name FieldPlanner
extends RefCounted
## Teilt das Ackerland in Schläge. Straßen, Wege und Bäche trennen es in Blöcke; jeder Block
## bekommt die Richtung des längsten angrenzenden Wegs und Streifen mit eigener Frucht.

## Wege wirken auch dann als Grenze, wenn sie schräg durch das Raster laufen.
const _BARRIER_REACH: float = 3.6
const _HEADING_BINS: int = 32
## Breite und Länge der Schläge in Bändern.
const _WIDTHS: Vector2i = Vector2i(3, 11)
const _LENGTHS: Vector2i = Vector2i(20, 48)
## Vorgewende an beiden Enden, dort laufen die Reihen quer.
const _HEADLAND: int = 2
## Über den Rand hinaus, damit unscharfe Übergänge im Shader noch die Frucht finden.
const _BLEED: int = 2
const _SHARES: Dictionary[CropCalendar.Crop, float] = {
	CropCalendar.Crop.WHEAT: 0.3, CropCalendar.Crop.BARLEY: 0.2, CropCalendar.Crop.RAPESEED: 0.15,
	CropCalendar.Crop.MAIZE: 0.13, CropCalendar.Crop.BEET: 0.1, CropCalendar.Crop.POTATO: 0.05,
	CropCalendar.Crop.CLOVER: 0.07,
}


## Zusammenhängendes Ackerland zwischen zwei Wegen.
class Block:
	extends RefCounted
	var direction: int
	## Kleinstes Band und Zahl der Bänder; x längs, y quer der Reihen.
	var first: Vector2i
	var size: Vector2i
	## Je Quadrat Richtung und Frucht.
	var codes: PackedByteArray = []


## Richtung und Frucht je Rasterpunkt, siehe [FieldCode].
var codes: PackedByteArray = []
var blocks: Array[Block] = []

var _raster: Raster
var _ground: PackedByteArray
## Block je Rasterpunkt, -1 außerhalb.
var _owners: PackedInt32Array = []
## Richtung des Wegs plus eins, 0 abseits von Wegen.
var _headings: PackedInt32Array = []
## Ackerstücke einer Zeile: (Zeile, von, bis).
var _runs: Array[Vector3i] = []
var _parents: PackedInt32Array = []


func _init(ground: GroundBuilder) -> void:
	_raster = ground.raster
	_ground = ground.ground
	_owners.resize(_raster.cell_count())
	_owners.fill(-1)
	_headings.resize(_raster.cell_count())
	codes.resize(_raster.cell_count() * 2)


func plan(segments: Array[RoadSegment], streams: Array[LinearFeature]) -> void:
	for segment: RoadSegment in segments:
		if not segment.bridge:
			_draw_barrier(segment.points, segment.widest() * 0.5)
	for stream: LinearFeature in streams:
		_draw_barrier(stream.points, stream.width * 0.5)
	_find_blocks()
	var extents: Array[Rect2i] = _measure_blocks()
	for number: int in blocks.size():
		_divide(number, extents[number])
	_run_by_rows(_store_row)
	var source: PackedByteArray = codes.duplicate()
	_run_by_rows(_bleed_row.bind(source))


func _run_by_rows(work: Callable) -> void:
	WorkerThreadPool.wait_for_group_task_completion(
		WorkerThreadPool.add_group_task(work, _raster.size.y)
	)


func _draw_barrier(points: PackedVector3Array, half_width: float) -> void:
	for index: int in range(1, points.size()):
		var a: Vector2 = Vector2(points[index - 1].x, points[index - 1].z)
		var b: Vector2 = Vector2(points[index].x, points[index].z)
		var heading: int = FieldCode.direction_byte((b - a).angle()) + 1
		_raster.visit_near_line(
			a, b, half_width + _BARRIER_REACH,
			func(cell: int, _distance: float, _along: float) -> void: _headings[cell] = heading
		)


func _is_field(cell: int) -> bool:
	return _ground[cell] & ~WorldData.OCCUPIED_BIT == WorldTypes.Ground.FIELD_CROP


## Verbindet die Ackerstücke benachbarter Zeilen zu Blöcken.
func _find_blocks() -> void:
	var above: Vector2i = Vector2i.ZERO
	for row: int in _raster.size.y:
		var start: int = _runs.size()
		var from: int = -1
		for column: int in _raster.size.x + 1:
			var cell: int = row * _raster.size.x + column
			var inside: bool = column < _raster.size.x and _headings[cell] == 0 and _is_field(cell)
			if inside and from < 0:
				from = column
			elif not inside and from >= 0:
				_parents.append(_runs.size())
				_runs.append(Vector3i(row, from, column - 1))
				from = -1
		var other: int = above.x
		for number: int in range(start, _runs.size()):
			while other < above.y and _runs[other].z < _runs[number].y:
				other += 1
			var next: int = other
			while next < above.y and _runs[next].y <= _runs[number].z:
				_parents[_root(number)] = _root(next)
				next += 1
		above = Vector2i(start, _runs.size())
	var numbers: Dictionary[int, int] = {}
	for number: int in _runs.size():
		var root: int = _root(number)
		if not numbers.has(root):
			numbers[root] = blocks.size()
			blocks.append(Block.new())
		var run: Vector3i = _runs[number]
		for column: int in range(run.y, run.z + 1):
			_owners[run.x * _raster.size.x + column] = numbers[root]


func _root(number: int) -> int:
	while _parents[number] != number:
		_parents[number] = _parents[_parents[number]]
		number = _parents[number]
	return number


## Richtung aller Blöcke aus den angrenzenden Wegen, dann ihre Ausdehnung in Bändern.
func _measure_blocks() -> Array[Rect2i]:
	var width: int = _raster.size.x
	var votes: PackedInt32Array = []
	votes.resize(blocks.size() * _HEADING_BINS)
	for cell: int in range(width, _headings.size() - width):
		if _headings[cell] == 0:
			continue
		var bin: int = floori((_headings[cell] - 1) * _HEADING_BINS / 256.0)
		for near: int in [cell - 1, cell + 1, cell - width, cell + width] as Array[int]:
			if _owners[near] >= 0:
				votes[_owners[near] * _HEADING_BINS + bin] += 1
	for number: int in blocks.size():
		blocks[number].direction = _strongest(votes.slice(
			number * _HEADING_BINS, (number + 1) * _HEADING_BINS
		))
	var lows: Array[Vector2i] = []
	var highs: Array[Vector2i] = []
	lows.resize(blocks.size())
	highs.resize(blocks.size())
	lows.fill(Vector2i.MAX)
	highs.fill(Vector2i.MIN)
	for run: Vector3i in _runs:
		var owner: int = _owners[run.x * width + run.y]
		for column: int in [run.y, run.z] as Array[int]:
			var band: Vector2i = _band_at(_raster.position_of(column, run.x), blocks[owner].direction)
			lows[owner] = lows[owner].min(band)
			highs[owner] = highs[owner].max(band)
	var result: Array[Rect2i] = []
	for number: int in blocks.size():
		result.append(Rect2i(lows[number], highs[number] - lows[number] + Vector2i.ONE))
	return result


## Häufigste Richtung; Nachbarfächer zählen halb.
static func _strongest(votes: PackedInt32Array) -> int:
	var best: int = 0
	var most: float = -1.0
	for bin: int in _HEADING_BINS:
		var sum: float = votes[bin] + 0.5 * (
			votes[posmod(bin - 1, _HEADING_BINS)] + votes[(bin + 1) % _HEADING_BINS]
		)
		if sum > most:
			most = sum
			best = bin
	return roundi((best + 0.5) * 256.0 / _HEADING_BINS) & 0xFF


static func _band_at(place: Vector2, direction: int) -> Vector2i:
	return Vector2i((FieldCode.to_frame(place, direction) / FieldCode.BAND).floor())


## Schneidet einen Block in Streifen und diese in Schläge mit wechselnder Frucht.
func _divide(number: int, extent: Rect2i) -> void:
	var block: Block = blocks[number]
	block.first = extent.position
	block.size = extent.size
	block.codes.resize(extent.size.x * extent.size.y * 2)
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = hash(extent.position) + block.direction
	var is_inside: PackedByteArray = _inside_of(number)
	var last: int = -1
	var row: int = 0
	while row < extent.size.y:
		var width: int = random.randi_range(_WIDTHS.x, _WIDTHS.y)
		if extent.size.y - row - width < _WIDTHS.x:
			width = extent.size.y - row
		var column: int = 0
		while column < extent.size.x:
			var length: int = random.randi_range(_LENGTHS.x, _LENGTHS.y)
			if extent.size.x - column - length < floori(_LENGTHS.x * 0.5):
				length = extent.size.x - column
			var crop: int = _choose(random, last)
			last = crop
			_sow(
				block, Rect2i(column, row, length, width), is_inside,
				FieldCode.crop_byte(crop, random.randi_range(0, FieldCode.VARIANTS - 1))
			)
			column += length
		row += width


## Ob die Mitte jedes Quadrats im Block liegt.
func _inside_of(number: int) -> PackedByteArray:
	var block: Block = blocks[number]
	var axis: Vector2 = FieldCode.along(block.direction)
	var across: Vector2 = -axis.orthogonal()
	var result: PackedByteArray = []
	result.resize(block.size.x * block.size.y)
	for row: int in block.size.y:
		for column: int in block.size.x:
			var middle: Vector2 = (
				Vector2(block.first + Vector2i(column, row)) + Vector2(0.5, 0.5)
			) * FieldCode.BAND
			var cell: Vector2i = Vector2i(
				((axis * middle.x + across * middle.y - _raster.origin) / _raster.step).round()
			)
			if Rect2i(Vector2i.ZERO, _raster.size).has_point(cell):
				var owner: int = _owners[cell.y * _raster.size.x + cell.x]
				result[row * block.size.x + column] = 1 if owner == number else 0
	return result


func _sow(block: Block, part: Rect2i, is_inside: PackedByteArray, crop: int) -> void:
	for row: int in range(part.position.y, part.end.y):
		for column: int in range(part.position.x, part.end.x):
			var is_headland: bool = false
			for side: int in [-1, 1] as Array[int]:
				var near: int = column + side * _HEADLAND
				if (
					near < part.position.x or near >= part.end.x
					or is_inside[row * block.size.x + near] == 0
				):
					is_headland = true
			var at: int = (row * block.size.x + column) * 2
			block.codes[at] = (block.direction + (128 if is_headland else 0)) & 0xFF
			block.codes[at + 1] = crop


static func _choose(random: RandomNumberGenerator, avoided: int) -> int:
	while true:
		var choice: float = random.randf()
		for crop: CropCalendar.Crop in _SHARES:
			choice -= _SHARES[crop]
			if choice < 0.0:
				if crop == avoided:
					break
				return crop
	return CropCalendar.Crop.WHEAT


func _store_row(row: int) -> void:
	for column: int in _raster.size.x:
		var cell: int = row * _raster.size.x + column
		if _owners[cell] < 0:
			continue
		var block: Block = blocks[_owners[cell]]
		var band: Vector2i = (
			_band_at(_raster.position_of(column, row), block.direction) - block.first
		).clamp(Vector2i.ZERO, block.size - Vector2i.ONE)
		var at: int = (band.y * block.size.x + band.x) * 2
		codes[cell * 2] = block.codes[at]
		codes[cell * 2 + 1] = block.codes[at + 1]


## Übernimmt neben einem Feld dessen Frucht.
func _bleed_row(row: int, source: PackedByteArray) -> void:
	var width: int = _raster.size.x
	if row < _BLEED or row >= _raster.size.y - _BLEED:
		return
	for column: int in range(_BLEED, width - _BLEED):
		var cell: int = row * width + column
		if source[cell * 2 + 1] != 0:
			continue
		for distance: int in range(1, _BLEED + 1):
			for near: int in [
				cell - distance, cell + distance, cell - width * distance, cell + width * distance
			] as Array[int]:
				if source[near * 2 + 1] != 0:
					codes[cell * 2] = source[near * 2]
					codes[cell * 2 + 1] = source[near * 2 + 1]
					break
			if codes[cell * 2 + 1] != 0:
				break
