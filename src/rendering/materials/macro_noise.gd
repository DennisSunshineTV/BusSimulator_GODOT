class_name MacroNoise
extends RefCounted
## Zwei unabhängige, großflächige Rauschfelder in Rot und Grün. Fast alle Oberflächen
## brechen damit ihre Kachelung auf.

const _SIZE: int = 256

static var _shared: ImageTexture


static func shared() -> ImageTexture:
	if _shared == null:
		_shared = _create()
	return _shared


static func _create() -> ImageTexture:
	var channels: Array[PackedByteArray] = []
	for seed_value: int in [501, 502] as Array[int]:
		var noise: FastNoiseLite = FastNoiseLite.new()
		noise.seed = seed_value
		noise.frequency = 5.0 / _SIZE
		noise.fractal_octaves = 5
		channels.append(noise.get_seamless_image(_SIZE, _SIZE).get_data())
	var data: PackedByteArray = []
	data.resize(_SIZE * _SIZE * 2)
	for index: int in _SIZE * _SIZE:
		data[index * 2] = channels[0][index]
		data[index * 2 + 1] = channels[1][index]
	var image: Image = Image.create_from_data(_SIZE, _SIZE, false, Image.FORMAT_RG8, data)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
