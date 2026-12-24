class_name LeafTexture
extends RefCounted
## Zeichnet Laub- und Nadelzweige als freigestellte Texturen.

const SIZE: int = 512

var _pixels: PackedByteArray = []
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


static func create(leaf: TreeSpecies.Leaf) -> Image:
	var painter: LeafTexture = LeafTexture.new()
	painter._random.seed = 9000 + leaf
	painter._pixels.resize(SIZE * SIZE * 4)
	# Farbe auch dort setzen, wo nichts gezeichnet wird: verhindert dunkle Säume.
	for index: int in range(0, painter._pixels.size(), 4):
		painter._pixels[index] = 150
		painter._pixels[index + 1] = 152
		painter._pixels[index + 2] = 140
	match leaf:
		TreeSpecies.Leaf.BROAD:
			painter._paint_cluster(230, 0.052, 0.46)
		TreeSpecies.Leaf.SMALL:
			painter._paint_cluster(330, 0.04, 0.55)
		TreeSpecies.Leaf.NEEDLE:
			painter._paint_needles()
	var image: Image = Image.create_from_data(
		SIZE, SIZE, false, Image.FORMAT_RGBA8, painter._pixels
	)
	image.generate_mipmaps()
	return image


## Kahle Zweige, die vom Mittelpunkt nach außen wachsen.
static func create_twigs() -> Image:
	var painter: LeafTexture = LeafTexture.new()
	painter._random.seed = 9100
	painter._pixels.resize(SIZE * SIZE * 4)
	for index: int in range(0, painter._pixels.size(), 4):
		painter._pixels[index] = 150
		painter._pixels[index + 1] = 152
		painter._pixels[index + 2] = 140
	for number: int in 8:
		var angle: float = TAU * (number + painter._random.randf_range(-0.3, 0.3)) / 8.0
		painter._grow_twig(Vector2(0.5, 0.5), angle, painter._random.randf_range(0.36, 0.47), 0.0062, 3)
	var image: Image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, painter._pixels)
	image.generate_mipmaps()
	return image


func _grow_twig(from: Vector2, angle: float, length: float, width: float, depth: int) -> void:
	const PIECES: int = 7
	var place: Vector2 = from
	for piece: int in PIECES:
		angle += _random.randf_range(-0.16, 0.16)
		var next: Vector2 = place + Vector2.from_angle(angle) * length / PIECES
		var here: float = width * (1.0 - 0.75 * piece / PIECES)
		_paint_leaf(
			(place + next) * 0.5, Vector2.from_angle(angle), length / PIECES * 0.75,
			maxf(here, 0.0013), _random.randf_range(0.75, 1.1)
		)
		if depth > 0 and piece > 0:
			var side: float = 1.0 if piece % 2 == 0 else -1.0
			_grow_twig(
				next, angle + side * _random.randf_range(0.5, 0.95),
				length * (1.0 - piece / float(PIECES)) * 0.62, here * 0.62, depth - 1
			)
		place = next


## Blätter auf einer Kreisfläche; außen liegende zeigen nach außen.
func _paint_cluster(count: int, length: float, slimness: float) -> void:
	for number: int in count:
		var angle: float = number * 2.39996
		var distance: float = sqrt((number + 0.5) / count) * (0.49 - length * 0.55)
		var center: Vector2 = Vector2(0.5, 0.5) + Vector2.from_angle(angle) * distance
		var direction: Vector2 = Vector2.from_angle(angle + _random.randf_range(-1.1, 1.1))
		var size: float = length * _random.randf_range(0.75, 1.15)
		_paint_leaf(center, direction, size, size * slimness, _random.randf_range(0.62, 1.15))


## Spitzovales Blatt mit heller Mittelrippe.
func _paint_leaf(
	center: Vector2, direction: Vector2, half_length: float, half_width: float, shade: float
) -> void:
	var reach: int = ceili(half_length * SIZE) + 1
	var middle: Vector2i = Vector2i(center * SIZE)
	var across: Vector2 = Vector2(-direction.y, direction.x)
	for y: int in range(maxi(middle.y - reach, 0), mini(middle.y + reach, SIZE - 1) + 1):
		for x: int in range(maxi(middle.x - reach, 0), mini(middle.x + reach, SIZE - 1) + 1):
			var offset: Vector2 = Vector2(x + 0.5, y + 0.5) / SIZE - center
			var along: float = offset.dot(direction) / half_length
			if absf(along) >= 1.0:
				continue
			var side: float = offset.dot(across)
			var width: float = half_width * (1.0 - along * along) * (1.0 - along * 0.25)
			var cover: float = clampf((width - absf(side)) * SIZE + 0.5, 0.0, 1.0)
			if cover <= 0.0:
				continue
			var tone: float = shade * (1.0 + (0.12 if side > 0.0 else -0.1))
			if absf(side) * SIZE < 0.9:
				tone *= 1.18
			_put(x, y, tone, cover)


## Fichtenzweig: Hauptachse nach rechts, Seitentriebe mit dichten Nadeln.
func _paint_needles() -> void:
	_paint_shoot(Vector2(0.0, 0.5), Vector2.RIGHT, 0.97, 0.045)
	for number: int in 24:
		var at: float = 0.05 + number / 24.0 * 0.86
		var side: float = 1.0 if number % 2 == 0 else -1.0
		var length: float = (0.43 - at * 0.28) * _random.randf_range(0.85, 1.08)
		_paint_shoot(
			Vector2(at, 0.5), Vector2.from_angle(side * _random.randf_range(0.75, 1.0)),
			length, 0.036
		)


func _paint_shoot(from: Vector2, direction: Vector2, length: float, needle: float) -> void:
	var count: int = int(length * 190.0)
	for number: int in count:
		var base: Vector2 = from + direction * length * number / count
		for side: float in [-1.0, 1.0] as Array[float]:
			var heading: Vector2 = direction.rotated(side * _random.randf_range(0.5, 0.95))
			_paint_leaf(
				base + heading * needle * 0.5, heading, needle * 0.62, 0.0042,
				_random.randf_range(0.6, 1.2)
			)


func _put(x: int, y: int, tone: float, cover: float) -> void:
	var index: int = (y * SIZE + x) * 4
	var value: int = clampi(int(150.0 * tone), 0, 255)
	_pixels[index] = int(lerpf(_pixels[index], value, cover))
	_pixels[index + 1] = int(lerpf(_pixels[index + 1], mini(value + 4, 255), cover))
	_pixels[index + 2] = int(lerpf(_pixels[index + 2], value * 0.88, cover))
	_pixels[index + 3] = maxi(_pixels[index + 3], int(cover * 255.0))
