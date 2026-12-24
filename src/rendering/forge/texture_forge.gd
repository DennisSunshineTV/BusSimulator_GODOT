class_name TextureForge
extends RefCounted
## Berechnet Oberflächen per Compute-Shader auf einem eigenen Rendergerät.
##
## Ein Exemplar gehört dem Thread, der es geöffnet hat, und wird dort mit
## [method close] wieder geschlossen. Ohne Grafikkarte, etwa in Tests mit
## [code]--headless[/code], liefert [method open] [code]null[/code].

const _FINISH: String = "res://src/rendering/forge/finish.glsl"
const _MIPMAPS: String = "res://src/rendering/forge/mipmaps.glsl"
const _FILL: String = "res://src/rendering/forge/fill.glsl"
const _COVERAGE: String = "res://src/rendering/forge/coverage.glsl"
## Ab dieser Deckung zeichnen die Pflanzenshader einen Bildpunkt.
const CUTOUT_THRESHOLD: float = 0.45
const _HIGHEST_GAIN: float = 12.0
const _GROUP: int = 8
## Bildzeilen je Auftrag. Kurze Aufträge halten auch schwache Karten bedienbar.
const _ROWS_PER_STEP: int = 256
const _MAPS: int = 3
const _BYTES: int = 4

var _device: RenderingDevice
var _programs: Dictionary[String, Program] = {}


class Program:
	extends RefCounted
	var shader: RID
	var pipeline: RID


static func open() -> TextureForge:
	var device: RenderingDevice = RenderingServer.create_local_rendering_device()
	if device == null:
		return null
	var workshop: TextureForge = TextureForge.new()
	workshop._device = device
	return workshop


func close() -> void:
	for program: Program in _programs.values() as Array[Program]:
		_device.free_rid(program.pipeline)
		_device.free_rid(program.shader)
	_programs.clear()
	_device.free()


## Prüfsumme des übersetzten Programms; ändert sich mit jeder Änderung am Shader.
static func fingerprint(path: String) -> String:
	var file: RDShaderFile = load(path)
	var bytes: PackedByteArray = file.get_spirv().bytecode_compute
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_MD5)
	context.update(bytes)
	return context.finish().hex_encode()


## Farbe (mit Deckung), Normalen und ORM samt Mipmaps, unkomprimiert.
func forge(recipe: SurfaceRecipe) -> Array[Image]:
	var size: int = recipe.resolution
	var pixels: int = size * size
	var stride: int = _pixels_with_mipmaps(size)
	var heights: RID = _device.storage_buffer_create(pixels * _BYTES)
	var colors: RID = _device.storage_buffer_create(pixels * _BYTES)
	var details: RID = _device.storage_buffer_create(pixels * _BYTES)
	var output: RID = _device.storage_buffer_create(stride * _BYTES * _MAPS)
	_paint(recipe, [heights, colors, details])
	_finish_maps(recipe, [heights, colors, details, output], stride)
	_shrink(size, recipe.is_cutout, output, stride)
	if recipe.is_cutout:
		_keep_coverage(size, output)
		_fill_empty(size, output, stride)

	var result: Array[Image] = _read_back(output, size, stride, _MAPS)
	for buffer: RID in [heights, colors, details, output] as Array[RID]:
		_device.free_rid(buffer)
	return result


## Ergänzt Mipmaps und füllt die Farbe leerer Bildpunkte. Beide Bilder sind quadratisch,
## gleich groß und liegen als RGBA8 ohne Mipmaps vor.
func complete_cutout(albedo: Image, normal: Image) -> Array[Image]:
	var size: int = albedo.get_width()
	var stride: int = _pixels_with_mipmaps(size)
	var output: RID = _device.storage_buffer_create(stride * _BYTES * _MAPS)
	_device.buffer_update(output, 0, size * size * _BYTES, albedo.get_data())
	_device.buffer_update(output, stride * _BYTES, size * size * _BYTES, normal.get_data())
	_shrink(size, true, output, stride)
	_keep_coverage(size, output)
	_fill_empty(size, output, stride)
	var result: Array[Image] = _read_back(output, size, stride, 2)
	_device.free_rid(output)
	return result


func _read_back(output: RID, size: int, stride: int, count: int) -> Array[Image]:
	var result: Array[Image] = []
	for index: int in count:
		var data: PackedByteArray = _device.buffer_get_data(
			output, index * stride * _BYTES, stride * _BYTES
		)
		result.append(Image.create_from_data(size, size, true, Image.FORMAT_RGBA8, data))
	return result


func _paint(recipe: SurfaceRecipe, buffers: Array[RID]) -> void:
	var program: Program = _program(recipe.program)
	var slots: PackedInt32Array = [0, 1, 2]
	var parts: RID = RID()
	if not recipe.parts.is_empty():
		var data: PackedByteArray = recipe.parts.to_byte_array()
		parts = _device.storage_buffer_create(data.size(), data)
		buffers = buffers + ([parts] as Array[RID])
		slots.append(4)
	var bindings: RID = _bind(program, buffers, slots)
	for row: int in range(0, recipe.resolution, _ROWS_PER_STEP):
		var constants: PackedByteArray = []
		constants.resize(16)
		constants.encode_u32(0, recipe.resolution)
		constants.encode_float(4, recipe.tile_size)
		constants.encode_u32(8, recipe.seed_value)
		constants.encode_u32(12, row)
		constants.append_array(recipe.padded_values().to_byte_array())
		var rows: int = mini(_ROWS_PER_STEP, recipe.resolution - row)
		_dispatch(program, bindings, constants, recipe.resolution, rows)
	if parts.is_valid():
		_device.free_rid(parts)


func _finish_maps(recipe: SurfaceRecipe, buffers: Array[RID], stride: int) -> void:
	var program: Program = _program(_FINISH)
	var constants: PackedByteArray = []
	constants.resize(32)
	constants.encode_u32(0, recipe.resolution)
	constants.encode_u32(4, stride)
	constants.encode_float(8, recipe.tile_size / recipe.resolution)
	constants.encode_float(12, recipe.reach)
	constants.encode_float(16, recipe.cavity)
	var bindings: RID = _bind(program, buffers, [0, 1, 2, 3])
	_dispatch(program, bindings, constants, recipe.resolution, recipe.resolution)


func _shrink(size: int, is_cutout: bool, output: RID, stride: int) -> void:
	var program: Program = _program(_MIPMAPS)
	var bindings: RID = _bind(program, [output], [3])
	var offset: int = 0
	while size > 1:
		var constants: PackedByteArray = []
		constants.resize(32)
		constants.encode_u32(0, size)
		constants.encode_u32(4, offset)
		constants.encode_u32(8, offset + size * size)
		constants.encode_u32(12, stride)
		constants.encode_u32(16, 1 if is_cutout else 0)
		offset += size * size
		size = floori(size * 0.5)
		_dispatch(program, bindings, constants, size, size)


## Hebt die Deckungswerte jeder Stufe so an, dass ebenso viel sichtbar bleibt wie in voller Größe.
func _keep_coverage(size: int, output: RID) -> void:
	const BINS: int = 256
	var program: Program = _program(_COVERAGE)
	var counts: RID = _device.storage_buffer_create(BINS * _BYTES)
	var bindings: RID = _bind(program, [output, counts], [3, 5])
	var threshold: int = roundi(CUTOUT_THRESHOLD * 255.0)
	var wanted: float = -1.0
	var offset: int = 0
	while size >= 1:
		_device.buffer_clear(counts, 0, BINS * _BYTES)
		var constants: PackedByteArray = []
		constants.resize(16)
		constants.encode_u32(0, size)
		constants.encode_u32(4, offset)
		_dispatch(program, bindings, constants, size, size)
		var bins: PackedInt32Array = _device.buffer_get_data(counts).to_int32_array()
		var visible: int = 0
		var value: int = BINS
		if wanted < 0.0:
			while value > threshold:
				value -= 1
				visible += bins[value]
			wanted = visible / float(size * size)
		else:
			while value > 1 and visible < wanted * size * size:
				value -= 1
				visible += bins[value]
			constants.encode_u32(8, 1)
			constants.encode_float(12, minf(threshold / float(value), _HIGHEST_GAIN))
			_dispatch(program, bindings, constants, size, size)
		offset += size * size
		size = floori(size * 0.5)
	_device.free_rid(counts)


## Füllt leere Bildpunkte von der kleinsten zur größten Stufe.
func _fill_empty(resolution: int, output: RID, stride: int) -> void:
	var program: Program = _program(_FILL)
	var bindings: RID = _bind(program, [output], [3])
	var size: int = 2
	while size <= resolution:
		var constants: PackedByteArray = []
		constants.resize(16)
		constants.encode_u32(0, size)
		constants.encode_u32(4, stride - _pixels_with_mipmaps(size))
		constants.encode_u32(8, stride)
		_dispatch(program, bindings, constants, size, size)
		size *= 2


func _program(path: String) -> Program:
	if not _programs.has(path):
		var file: RDShaderFile = load(path)
		var program: Program = Program.new()
		program.shader = _device.shader_create_from_spirv(file.get_spirv(), path.get_file())
		program.pipeline = _device.compute_pipeline_create(program.shader)
		_programs[path] = program
	return _programs[path]


func _bind(program: Program, buffers: Array[RID], slots: PackedInt32Array) -> RID:
	var uniforms: Array[RDUniform] = []
	for index: int in buffers.size():
		var uniform: RDUniform = RDUniform.new()
		uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		uniform.binding = slots[index]
		uniform.add_id(buffers[index])
		uniforms.append(uniform)
	return _device.uniform_set_create(uniforms, program.shader, 0)


func _dispatch(
	program: Program, bindings: RID, constants: PackedByteArray, width: int, height: int
) -> void:
	var list: int = _device.compute_list_begin()
	_device.compute_list_bind_compute_pipeline(list, program.pipeline)
	_device.compute_list_bind_uniform_set(list, bindings, 0)
	_device.compute_list_set_push_constant(list, constants, constants.size())
	_device.compute_list_dispatch(
		list, ceili(width / float(_GROUP)), ceili(height / float(_GROUP)), 1
	)
	_device.compute_list_end()
	_device.submit()
	_device.sync()


static func _pixels_with_mipmaps(size: int) -> int:
	var total: int = 0
	while size >= 1:
		total += size * size
		size = floori(size * 0.5)
	return total
