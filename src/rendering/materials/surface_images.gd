class_name SurfaceImages
extends RefCounted
## Fertige Texturen einer Oberfläche samt Mipmaps.

var albedo: Image
var normal: Image
var orm: Image
## Mittlere Farbe in linearem Licht.
var average: Color = Color(0.2, 0.2, 0.2)


## Berechnet und komprimiert die Oberfläche. Ohne Grafikkarte entsteht eine einfarbige
## Ersatzfläche, damit Tests ohne Bildausgabe dieselben Wege gehen.
static func forge(recipe: SurfaceRecipe, workshop: TextureForge) -> SurfaceImages:
	if workshop == null:
		return _plain()
	var raw: Array[Image] = workshop.forge(recipe)
	var images: SurfaceImages = SurfaceImages.new()
	images.average = _smallest_mipmap(raw[0]).srgb_to_linear()
	images.albedo = _compressed(
		raw[0], Image.USED_CHANNELS_RGBA if recipe.is_cutout else Image.USED_CHANNELS_RGB
	)
	images.normal = _compressed(raw[1], Image.USED_CHANNELS_RG)
	images.orm = _compressed(raw[2], Image.USED_CHANNELS_RGB)
	return images


## Freigestelltes Bild aus der Bildausgabe: Farbe mit Deckung und Normalen, gleich groß.
static func from_cutout(raw: Array[Image], workshop: TextureForge) -> SurfaceImages:
	if workshop == null or raw.is_empty():
		return _plain()
	var maps_with_levels: Array[Image] = workshop.complete_cutout(raw[0], raw[1])
	var images: SurfaceImages = _plain()
	images.average = _smallest_mipmap(maps_with_levels[0]).srgb_to_linear()
	images.albedo = _compressed(maps_with_levels[0], Image.USED_CHANNELS_RGBA)
	images.normal = _compressed(maps_with_levels[1], Image.USED_CHANNELS_RGB)
	return images


func maps() -> Array[Image]:
	return [albedo, normal, orm]


static func _plain() -> SurfaceImages:
	const SIZE: int = 4
	var images: SurfaceImages = SurfaceImages.new()
	images.albedo = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	images.albedo.fill(images.average.linear_to_srgb())
	images.normal = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	images.normal.fill(Color(0.5, 0.5, 1.0))
	images.orm = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	images.orm.fill(Color(1.0, 0.9, 0.0))
	for image: Image in images.maps():
		image.generate_mipmaps()
	return images


static func _smallest_mipmap(image: Image) -> Color:
	var data: PackedByteArray = image.get_data()
	var at: int = data.size() - 4
	return Color8(data[at], data[at + 1], data[at + 2])


## Die Kanäle bestimmen das Format; aus dem Inhalt erraten, passten Bilder eines Texturfelds nicht
## zusammen. Exportierte Spiele können je nach Bauart nicht komprimieren; dann bleibt das Original.
static func _compressed(image: Image, channels: Image.UsedChannels) -> Image:
	var copy: Image = image.duplicate()
	return copy if copy.compress_from_channels(Image.COMPRESS_S3TC, channels) == OK else image
