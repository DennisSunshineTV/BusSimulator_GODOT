class_name MaterialLibrary
extends RefCounted
## Erzeugt und verwaltet alle gemeinsam genutzten Materialien.
##
## Gleiche Materialien werden geteilt, damit der Renderer Zeichenaufrufe bündeln
## kann. Meshes mit Texturen verwenden UV-Koordinaten in Metern.

signal _batch_finished

const PAINT_YELLOW: StringName = &"paint_yellow"
const CHROME: StringName = &"chrome"
const RUBBER: StringName = &"rubber"
const GLASS: StringName = &"glass"
const LAMP: StringName = &"lamp"

const _WEATHERED_SHADER: Shader = preload("res://src/rendering/weather/weathered.gdshader")

static var _shared: MaterialLibrary

var _materials: Dictionary[StringName, BaseMaterial3D] = {}
var _world_mapped: Dictionary[StringName, ShaderMaterial] = {}
## Bilddaten bleiben erhalten, bis die Texturfelder des Geländes gebaut sind.
var _images: Dictionary[StringName, SurfaceImages] = {}
var _open_jobs: int = 0
var _total_jobs: int = 0


static func shared() -> MaterialLibrary:
	if _shared == null:
		_shared = MaterialLibrary.new()
	return _shared


## Erzeugt alle fehlenden Materialien auf Hintergrundthreads.
func build(progress: LoadProgress, tree: SceneTree) -> void:
	_create_plain_materials()
	var missing: Array[SurfaceRecipe] = SurfaceRecipes.all().filter(_is_missing)
	if missing.is_empty():
		await tree.process_frame
		return
	_open_jobs = missing.size()
	_total_jobs = missing.size()
	progress.report(0.0, "Oberflächen werden berechnet")
	for recipe: SurfaceRecipe in missing:
		Jobs.submit(
			SurfaceCache.load_or_generate.bind(recipe), _on_images_ready.bind(recipe, progress)
		)
	Jobs.use_all_cores(true)
	await _batch_finished
	Jobs.use_all_cores(false)


func get_material(id: StringName) -> BaseMaterial3D:
	assert(_materials.has(id), "Material fehlt oder wurde noch nicht erzeugt: %s" % id)
	return _materials[id]


## Wetterfeste Variante mit Projektion aus Weltkoordinaten, für Meshes ohne passende UVs.
func get_world_mapped(id: StringName) -> ShaderMaterial:
	if not _world_mapped.has(id):
		var material: ShaderMaterial = create_weathered(id)
		material.set_shader_parameter(&"world_mapped", true)
		_world_mapped[id] = material
	return _world_mapped[id]


## Oberfläche, die Nässe und Schnee annimmt.
func create_weathered(id: StringName) -> ShaderMaterial:
	var source: ORMMaterial3D = get_material(id)
	var material: ShaderMaterial = _weathered()
	material.set_shader_parameter(&"albedo_map", source.albedo_texture)
	material.set_shader_parameter(&"normal_map", source.normal_texture)
	material.set_shader_parameter(&"orm_map", source.orm_texture)
	material.set_shader_parameter(&"tile_size", tile_size_of(id))
	return material


## Wetterfeste Oberfläche ohne Textur. [param is_painted] nimmt die Farbe der Eckpunkte.
func create_weathered_plain(
	color: Color, roughness: float, metallic: float, is_painted: bool = false
) -> ShaderMaterial:
	var material: ShaderMaterial = _weathered()
	material.set_shader_parameter(&"textured", false)
	material.set_shader_parameter(&"painted", is_painted)
	material.set_shader_parameter(&"tint", color)
	material.set_shader_parameter(&"roughness_scale", roughness)
	material.set_shader_parameter(&"metallic", metallic)
	material.set_shader_parameter(&"porosity", 0.15)
	return material


func _weathered() -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _WEATHERED_SHADER
	material.set_shader_parameter(&"macro_noise", MacroNoise.shared())
	return material


func _is_missing(recipe: SurfaceRecipe) -> bool:
	return not _materials.has(recipe.id)


func _on_images_ready(
	images: SurfaceImages, recipe: SurfaceRecipe, progress: LoadProgress
) -> void:
	var material: ORMMaterial3D = ORMMaterial3D.new()
	material.resource_name = recipe.id
	material.albedo_texture = ImageTexture.create_from_image(images.albedo)
	material.normal_enabled = true
	material.normal_texture = ImageTexture.create_from_image(images.normal)
	material.orm_texture = ImageTexture.create_from_image(images.orm)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	material.uv1_scale = Vector3.ONE / recipe.tile_size
	_materials[recipe.id] = material
	_images[recipe.id] = images

	_open_jobs -= 1
	progress.report(1.0 - _open_jobs / float(_total_jobs), "Oberflächen werden berechnet")
	if _open_jobs == 0:
		_batch_finished.emit()


func _create_plain_materials() -> void:
	if _materials.has(PAINT_YELLOW):
		return
	var paint: StandardMaterial3D = _plain(PAINT_YELLOW, Color(0.9, 0.58, 0.05), 0.45)
	paint.clearcoat_enabled = true
	paint.clearcoat = 1.0
	paint.clearcoat_roughness = 0.04

	var chrome: StandardMaterial3D = _plain(CHROME, Color(0.77, 0.78, 0.78), 0.08)
	chrome.metallic = 1.0

	_plain(RUBBER, Color(0.12, 0.12, 0.125), 0.85)

	var glass: StandardMaterial3D = _plain(GLASS, Color(0.12, 0.16, 0.15, 0.16), 0.02)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED

	var lamp: StandardMaterial3D = _plain(LAMP, Color.WHITE, 0.5)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.86, 0.66)
	lamp.emission_energy_multiplier = 6.0


func _plain(id: StringName, color: Color, roughness: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.resource_name = id
	material.albedo_color = color
	material.roughness = roughness
	_materials[id] = material
	return material


## Fasst Oberflächen zu Texturfeldern zusammen:
## Farbe, Normalen, ORM.
func create_texture_arrays(ids: Array[StringName]) -> Array[Texture2DArray]:
	var albedo: Array[Image] = []
	var normal: Array[Image] = []
	var orm: Array[Image] = []
	for id: StringName in ids:
		var images: SurfaceImages = _images[id]
		albedo.append(_resized(images.albedo))
		normal.append(_resized(images.normal))
		orm.append(_resized(images.orm))
	var result: Array[Texture2DArray] = []
	for list: Array[Image] in [albedo, normal, orm] as Array[Array]:
		var texture: Texture2DArray = Texture2DArray.new()
		texture.create_from_images(list)
		result.append(texture)
	return result


## Mittlere lineare Helligkeit der Farbtextur; nur vor [method release_images] gültig.
func mean_luminance(id: StringName) -> float:
	const SAMPLES: int = 32
	var image: Image = _images[id].albedo
	var total: float = 0.0
	for x: int in SAMPLES:
		for y: int in SAMPLES:
			total += image.get_pixel(
				floori((x + 0.5) * image.get_width() / SAMPLES),
				floori((y + 0.5) * image.get_height() / SAMPLES)
			).srgb_to_linear().get_luminance()
	return maxf(total / (SAMPLES * SAMPLES), 0.01)


## Kachelgröße einer Oberfläche in Metern.
func tile_size_of(id: StringName) -> float:
	return 1.0 / get_material(id).uv1_scale.x


## Gibt die nur für Texturfelder benötigten Bilddaten frei.
func release_images() -> void:
	_images.clear()


## Alle Ebenen eines Texturfelds brauchen dieselbe Auflösung.
static func _resized(image: Image) -> Image:
	const SIZE: int = 512
	if image.get_width() == SIZE:
		return image
	var copy: Image = image.duplicate()
	copy.clear_mipmaps()
	copy.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	copy.generate_mipmaps()
	return copy
