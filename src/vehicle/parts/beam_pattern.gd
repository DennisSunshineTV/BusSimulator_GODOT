class_name BeamPattern
extends RefCounted
## Lichtverteilung des Abblendlichts: helle Zone unter der Hell-Dunkel-Grenze, die rechts
## zum Fahrbahnrand hin ansteigt, und ein weicher Vorplatz vor dem Bus.

const HALF_ANGLE: float = 40.0
const _SIZE: int = 256
## Steigung der Grenze auf der rechten Seite.
const _RISE: float = 0.22

static var _shared: ImageTexture


static func shared() -> ImageTexture:
	if _shared == null:
		_shared = _create()
	return _shared


static func _create() -> ImageTexture:
	var data: PackedByteArray = []
	data.resize(_SIZE * _SIZE)
	var reach: float = tan(deg_to_rad(HALF_ANGLE))
	for row: int in _SIZE:
		for column: int in _SIZE:
			var x: float = ((column + 0.5) / _SIZE * 2.0 - 1.0) * reach
			var down: float = ((row + 0.5) / _SIZE * 2.0 - 1.0) * reach
			data[row * _SIZE + column] = roundi(255.0 * _intensity(x, down))
	var image: Image = Image.create_from_data(_SIZE, _SIZE, false, Image.FORMAT_L8, data)
	image.convert(Image.FORMAT_RGB8)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## Helligkeit in Richtung [param x] nach rechts und [param down] nach unten (Tangens).
static func _intensity(x: float, down: float) -> float:
	var below: float = down + clampf(x, 0.0, 0.25) * _RISE
	var edge: float = smoothstep(-0.012, 0.022, below)
	var spot: float = exp(-pow((x - 0.05) / 0.17, 2.0) - pow((below - 0.035) / 0.06, 2.0))
	var spread: float = exp(-pow(x / 0.42, 2.0) - pow(below / 0.2, 2.0))
	var foreground: float = exp(-pow(x / 0.5, 2.0) - pow(below / 0.45, 2.0))
	var rim: float = 1.0 - smoothstep(0.75, 0.98, Vector2(x, down).length() / tan(deg_to_rad(HALF_ANGLE)))
	var stray: float = 0.012 * exp(-pow(x / 0.5, 2.0))
	return clampf((edge * (spot * 0.72 + spread * 0.24 + foreground * 0.045) + stray) * rim, 0.0, 1.0)
