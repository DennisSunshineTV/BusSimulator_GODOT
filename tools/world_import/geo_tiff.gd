class_name GeoTiff
extends RefCounted
## Liest gekachelte Float32-GeoTIFFs (Deflate, Gleitkomma-Prädiktor), das Format
## des Copernicus-Höhenmodells.

const _TAG_WIDTH: int = 256
const _TAG_HEIGHT: int = 257
const _TAG_COMPRESSION: int = 259
const _TAG_PREDICTOR: int = 317
const _TAG_TILE_SIZE: int = 322
const _TAG_TILE_OFFSETS: int = 324
const _TAG_TILE_LENGTHS: int = 325
const _TAG_PIXEL_SCALE: int = 33550
const _TAG_TIE_POINT: int = 33922
const _TAG_GEO_KEYS: int = 34735
const _KEY_RASTER_TYPE: int = 1025
const _RASTER_PIXEL_IS_AREA: int = 1

var width: int
var height: int

var _file: FileAccess
var _tags: Dictionary[int, PackedFloat64Array] = {}
var _tile_size: int
## Pixelmitte statt Pixelecke, abhängig vom Rastertyp der Datei.
var _center_offset: float = 0.0
var _tiles: Dictionary[int, PackedFloat32Array] = {}


## Gibt [code]null[/code] zurück, wenn das Format nicht unterstützt wird.
static func open(path: String) -> GeoTiff:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_16() != 0x4949 or file.get_16() != 42:
		return null
	var tiff: GeoTiff = GeoTiff.new()
	tiff._file = file
	tiff._read_directory(file.get_32())
	if tiff._number(_TAG_COMPRESSION) != 8 or tiff._number(_TAG_PREDICTOR) != 3:
		return null
	return tiff


## Höhe an einer geografischen Position, bilinear interpoliert.
func sample(latitude: float, longitude: float) -> float:
	var scale: PackedFloat64Array = _tags[_TAG_PIXEL_SCALE]
	var tie: PackedFloat64Array = _tags[_TAG_TIE_POINT]
	var x: float = (longitude - tie[3]) / scale[0] - _center_offset
	var y: float = (tie[4] - latitude) / scale[1] - _center_offset
	var column: int = floori(x)
	var row: int = floori(y)
	return lerpf(
		lerpf(_pixel(column, row), _pixel(column + 1, row), x - column),
		lerpf(_pixel(column, row + 1), _pixel(column + 1, row + 1), x - column),
		y - row
	)


func _number(tag: int) -> int:
	return int(_tags[tag][0]) if _tags.has(tag) else 0


func _read_directory(offset: int) -> void:
	_file.seek(offset)
	var count: int = _file.get_16()
	for index: int in count:
		_file.seek(offset + 2 + index * 12)
		var tag: int = _file.get_16()
		var type: int = _file.get_16()
		var length: int = _file.get_32()
		var bytes_per_value: int = {3: 2, 4: 4, 12: 8}.get(type, 0)
		if bytes_per_value == 0:
			continue
		if bytes_per_value * length > 4:
			_file.seek(_file.get_32())
		var values: PackedFloat64Array = []
		for _value: int in length:
			match type:
				3: values.append(_file.get_16())
				4: values.append(_file.get_32())
				12: values.append(_file.get_double())
		_tags[tag] = values
	width = _number(_TAG_WIDTH)
	height = _number(_TAG_HEIGHT)
	_tile_size = _number(_TAG_TILE_SIZE)
	var keys: PackedFloat64Array = _tags.get(_TAG_GEO_KEYS, PackedFloat64Array())
	for index: int in range(4, keys.size() - 3, 4):
		if int(keys[index]) == _KEY_RASTER_TYPE and int(keys[index + 3]) == _RASTER_PIXEL_IS_AREA:
			_center_offset = 0.5


func _pixel(x: int, y: int) -> float:
	var column: int = clampi(x, 0, width - 1)
	var row: int = clampi(y, 0, height - 1)
	var tiles_per_row: int = ceili(width / float(_tile_size))
	var tile_x: int = floori(column / float(_tile_size))
	var tile_y: int = floori(row / float(_tile_size))
	var tile: int = tile_y * tiles_per_row + tile_x
	if not _tiles.has(tile):
		_tiles[tile] = _read_tile(tile)
	return _tiles[tile][(row - tile_y * _tile_size) * _tile_size + column - tile_x * _tile_size]


func _read_tile(tile: int) -> PackedFloat32Array:
	_file.seek(int(_tags[_TAG_TILE_OFFSETS][tile]))
	var packed: PackedByteArray = _file.get_buffer(int(_tags[_TAG_TILE_LENGTHS][tile]))
	var row_bytes: int = _tile_size * 4
	var source: PackedByteArray = packed.decompress(
		row_bytes * _tile_size, FileAccess.COMPRESSION_DEFLATE
	)
	var target: PackedByteArray = []
	target.resize(source.size())
	for row: int in _tile_size:
		var start: int = row * row_bytes
		var previous: int = 0
		for index: int in row_bytes:
			previous = (previous + source[start + index]) & 0xFF
			source[start + index] = previous
		# Der Prädiktor speichert die vier Byte-Ebenen getrennt, höchstwertige zuerst.
		for column: int in _tile_size:
			var at: int = start + column * 4
			target[at + 3] = source[start + column]
			target[at + 2] = source[start + _tile_size + column]
			target[at + 1] = source[start + _tile_size * 2 + column]
			target[at] = source[start + _tile_size * 3 + column]
	return target.to_float32_array()
