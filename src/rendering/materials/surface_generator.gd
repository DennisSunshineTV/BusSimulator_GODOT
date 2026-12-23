class_name SurfaceGenerator
extends RefCounted
## Berechnet aus einem [SurfaceRecipe] Farb-, Normalen- und ORM-Textur.
##
## Arbeitet nur auf [Image]-Daten und ist damit für Hintergrundthreads geeignet.

const _SEAM_BLEND: float = 0.08
const _PALETTE_STEPS: int = 256


static func generate(recipe: SurfaceRecipe) -> SurfaceImages:
	var size: int = recipe.resolution
	var height: PackedFloat32Array = []
	var tint: PackedFloat32Array = []
	height.resize(size * size)
	tint.resize(size * size)
	for layer: NoiseLayer in recipe.layers:
		_accumulate(layer, size, height, tint)
	if recipe.pattern != null:
		recipe.pattern.accumulate(size, height, tint)
	_normalize(height)
	_normalize(tint)

	var result: SurfaceImages = SurfaceImages.new()
	result.albedo = _build_albedo(recipe, height, tint)
	result.normal = _build_normal(recipe, height)
	result.orm = _build_orm(recipe, height)
	return result


static func _accumulate(
	layer: NoiseLayer, size: int, height: PackedFloat32Array, tint: PackedFloat32Array
) -> void:
	var noise: FastNoiseLite = layer.noise.duplicate()
	noise.frequency = layer.noise.frequency / size
	var samples: PackedByteArray = (
		noise.get_seamless_image(size, size, false, false, _SEAM_BLEND, true).get_data()
	)
	var height_factor: float = layer.height_weight / 255.0
	var tint_factor: float = layer.tint_weight / 255.0
	for index: int in samples.size():
		var sample: int = samples[index]
		height[index] += sample * height_factor
		tint[index] += sample * tint_factor


static func _normalize(values: PackedFloat32Array) -> void:
	var lowest: float = INF
	var highest: float = -INF
	for value: float in values:
		lowest = minf(lowest, value)
		highest = maxf(highest, value)
	var span: float = highest - lowest
	var factor: float = 1.0 / span if span > 0.000001 else 0.0
	for index: int in values.size():
		values[index] = (values[index] - lowest) * factor


static func _build_albedo(
	recipe: SurfaceRecipe, height: PackedFloat32Array, tint: PackedFloat32Array
) -> Image:
	var colors: PackedColorArray = []
	for step: int in _PALETTE_STEPS:
		colors.append(recipe.palette.sample(step / (_PALETTE_STEPS - 1.0)))
	var data: PackedByteArray = []
	data.resize(tint.size() * 3)
	var offset: int = 0
	for index: int in tint.size():
		var color: Color = colors[int(tint[index] * (_PALETTE_STEPS - 1.0))]
		var shade: float = (1.0 - recipe.cavity * 0.4 * (1.0 - height[index])) * 255.0
		data[offset] = int(color.r * shade)
		data[offset + 1] = int(color.g * shade)
		data[offset + 2] = int(color.b * shade)
		offset += 3
	return _to_image(recipe.resolution, data, false)


static func _build_normal(recipe: SurfaceRecipe, height: PackedFloat32Array) -> Image:
	var size: int = recipe.resolution
	# Steigung = Höhendifferenz über zwei Pixel, beides in Metern.
	var slope: float = recipe.relief * size / (2.0 * recipe.tile_size)
	var data: PackedByteArray = []
	data.resize(size * size * 3)
	var offset: int = 0
	for y: int in size:
		var row: int = y * size
		var row_above: int = ((y + size - 1) % size) * size
		var row_below: int = ((y + 1) % size) * size
		for x: int in size:
			var left: float = height[row + (x + size - 1) % size]
			var right: float = height[row + (x + 1) % size]
			var dx: float = (left - right) * slope
			# Godot erwartet OpenGL-Normalen: +Y zeigt im Bild nach oben.
			var dy: float = (height[row_below + x] - height[row_above + x]) * slope
			var scale: float = 127.5 / sqrt(dx * dx + dy * dy + 1.0)
			data[offset] = int(dx * scale + 127.5)
			data[offset + 1] = int(dy * scale + 127.5)
			data[offset + 2] = int(scale + 127.5)
			offset += 3
	return _to_image(size, data, true)


static func _build_orm(recipe: SurfaceRecipe, height: PackedFloat32Array) -> Image:
	var data: PackedByteArray = []
	data.resize(height.size() * 3)
	var offset: int = 0
	for index: int in height.size():
		var value: float = height[index]
		data[offset] = int((1.0 - recipe.cavity * (1.0 - value)) * 255.0)
		data[offset + 1] = int(lerpf(recipe.roughness_low, recipe.roughness_high, value) * 255.0)
		offset += 3
	return _to_image(recipe.resolution, data, false)


static func _to_image(size: int, data: PackedByteArray, is_normal: bool) -> Image:
	var image: Image = Image.create_from_data(size, size, false, Image.FORMAT_RGB8, data)
	image.generate_mipmaps(is_normal)
	return image
