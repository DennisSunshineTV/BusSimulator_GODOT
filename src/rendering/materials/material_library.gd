class_name MaterialLibrary
extends RefCounted
## Erzeugt und verwaltet alle gemeinsam genutzten Materialien.
##
## Gleiche Materialien werden geteilt, damit der Renderer Zeichenaufrufe bündeln
## kann. Meshes mit Texturen verwenden UV-Koordinaten in Metern.

signal _batch_finished
signal _reads_finished

## Bilder einer Oberfläche in der Reihenfolge von [method SurfaceImages.maps].
enum Map { ALBEDO, NORMAL, ORM }

const PAINT_YELLOW: StringName = &"paint_yellow"
const CHROME: StringName = &"chrome"
const RUBBER: StringName = &"rubber"
const GLASS: StringName = &"glass"
const LAMP: StringName = &"lamp"

const _WORKING: String = "Oberflächen werden berechnet"
const _WEATHERED_SHADER: Shader = preload("res://src/rendering/weather/weathered.gdshader")

static var _shared: MaterialLibrary

var _materials: Dictionary[StringName, BaseMaterial3D] = {}
var _world_mapped: Dictionary[StringName, ShaderMaterial] = {}
var _tile_sizes: Dictionary[StringName, float] = {}
## Bilddaten bleiben erhalten, bis die Texturfelder des Geländes gebaut sind.
var _images: Dictionary[StringName, SurfaceImages] = {}
var _averages: Dictionary[StringName, Color] = {}
var _fingerprints: Dictionary[StringName, String] = {}
var _progress: LoadProgress
var _open_jobs: int = 0
var _open_reads: int = 0
var _total_jobs: int = 0
var _uncached: Array[SurfaceRecipe] = []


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
	_progress = progress
	_open_jobs = missing.size()
	_open_reads = missing.size()
	_total_jobs = missing.size()
	_uncached.clear()
	progress.report(0.0, _WORKING)
	for recipe: SurfaceRecipe in missing:
		# Shaderdateien im Hauptthread laden: Aus Arbeitsthreads ließe Godot Ladeaufträge zurück.
		_fingerprints[recipe.id] = recipe.fingerprint()
		Jobs.submit(
			SurfaceCache.read_entry.bind(recipe.id, _fingerprints[recipe.id]), _on_read.bind(recipe)
		)
	Jobs.use_all_cores(true)
	await _reads_finished
	Jobs.use_all_cores(false)
	if not _uncached.is_empty():
		Jobs.submit(_forge.bind(_uncached.duplicate()), Callable())
		await _batch_finished
	_progress = null


func _on_read(images: SurfaceImages, recipe: SurfaceRecipe) -> void:
	if images == null:
		_uncached.append(recipe)
	else:
		_add_surface(images, recipe)
	_open_reads -= 1
	if _open_reads == 0:
		_reads_finished.emit()


## Berechnet Oberflächen nacheinander; ein Rendergerät gehört genau einem Thread.
func _forge(recipes: Array[SurfaceRecipe]) -> void:
	var workshop: TextureForge = TextureForge.open()
	for recipe: SurfaceRecipe in recipes:
		var images: SurfaceImages = SurfaceImages.forge(recipe, workshop)
		if workshop != null:
			SurfaceCache.write_entry(recipe.id, _fingerprints[recipe.id], images)
		_add_surface.call_deferred(images, recipe)
	if workshop != null:
		workshop.close()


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


func _add_surface(images: SurfaceImages, recipe: SurfaceRecipe) -> void:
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
	_averages[recipe.id] = images.average
	_tile_sizes[recipe.id] = recipe.tile_size

	_open_jobs -= 1
	if _progress != null:
		_progress.report(1.0 - _open_jobs / float(_total_jobs), _WORKING)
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


## Fasst Oberflächen gleicher Auflösung zu Texturfeldern zusammen, in der Reihenfolge von [enum Map].
func create_texture_arrays(ids: Array[StringName]) -> Array[Texture2DArray]:
	var result: Array[Texture2DArray] = []
	for map: Map in Map.values() as Array[Map]:
		result.append(create_texture_array(ids, map))
	return result


## Ein einzelnes Texturfeld. Nur anlegen, was wirklich gebraucht wird: Godot 4.8 merkt sich beim
## Hochladen allein die letzte Ebene. Wird ein Feld gleich wieder verworfen, zeigen die Aufträge der
## übrigen Ebenen auf ein gelöschtes Bild, und der Grafiktreiber stürzt ab.
func create_texture_array(ids: Array[StringName], map: Map) -> Texture2DArray:
	var layers: Array[Image] = []
	for id: StringName in ids:
		layers.append(_images[id].maps()[map])
	var texture: Texture2DArray = Texture2DArray.new()
	texture.create_from_images(layers)
	return texture


## Mittlere Farbe in linearem Licht.
func average_of(id: StringName) -> Color:
	return _averages[id]


## Mittlere lineare Helligkeit der Farbtextur.
func mean_luminance(id: StringName) -> float:
	return maxf(average_of(id).get_luminance(), 0.01)


## Kachelgröße einer Oberfläche in Metern.
func tile_size_of(id: StringName) -> float:
	return _tile_sizes[id]


## Beschreibt Shader und Werte einer Oberfläche; ändert sich mit jeder Änderung daran.
func fingerprint_of(id: StringName) -> String:
	return _fingerprints[id]


func has_images() -> bool:
	return not _images.is_empty()


## Gibt die nur für Texturfelder benötigten Bilddaten frei.
func release_images() -> void:
	_images.clear()

