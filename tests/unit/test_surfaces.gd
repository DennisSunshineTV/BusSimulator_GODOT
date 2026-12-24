extends TestCase
## Rezepte und Ablage der Oberflächen, ohne Grafikkarte. Die Texturen selbst prüft die
## Testgruppe [code]rendering[/code].

const _CACHE: String = "user://test_surface_cache"


func _exit_tree() -> void:
	if DirAccess.dir_exists_absolute(_CACHE):
		for file_name: String in DirAccess.get_files_at(_CACHE):
			DirAccess.remove_absolute(_CACHE.path_join(file_name))
		DirAccess.remove_absolute(_CACHE)


func _create_recipe() -> SurfaceRecipe:
	return SurfaceRecipe.new(&"probe", "plaster", 1.5, 0.01).with_colors([Color(0.5, 0.4, 0.3)])


## Rauschbild mit Mipmaps, damit jede Vertauschung auffällt.
func _create_images() -> SurfaceImages:
	var images: SurfaceImages = SurfaceImages.new()
	var maps: Array[Image] = []
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 5
	for map: int in 3:
		var data: PackedByteArray = []
		for byte: int in 32 * 32 * 4:
			data.append(random.randi_range(0, 255))
		var image: Image = Image.create_from_data(32, 32, false, Image.FORMAT_RGBA8, data)
		image.generate_mipmaps()
		maps.append(image)
	images.albedo = maps[0]
	images.normal = maps[1]
	images.orm = maps[2]
	images.average = Color(0.25, 0.5, 0.125)
	return images


func test_recipes_are_complete() -> void:
	var seen: Array[StringName] = []
	for recipe: SurfaceRecipe in SurfaceRecipes.all():
		check(recipe.id not in seen, "Eindeutig: %s" % recipe.id)
		seen.append(recipe.id)
		check(ResourceLoader.exists(recipe.program), "Programm: %s" % recipe.program)
		check(recipe.tile_size > 0.0 and recipe.reach > 0.0, "Maße: %s" % recipe.id)
		check(recipe.resolution == nearest_po2(recipe.resolution), "Auflösung: %s" % recipe.id)
		check_equal(recipe.padded_values().size(), 24, "Werte: %s" % recipe.id)


func test_missing_graphics_card_yields_plain_surface() -> void:
	check(TextureForge.open() == null, "Ohne Bildausgabe gibt es kein Rendergerät")
	var images: SurfaceImages = SurfaceImages.forge(_create_recipe(), null)
	for image: Image in images.maps():
		check(not image.is_empty() and image.has_mipmaps(), "Ersatzbild vollständig")
		check_equal(image.get_size(), images.albedo.get_size(), "Gleiche Größe")


func test_cache_round_trip_and_invalidation() -> void:
	var recipe: SurfaceRecipe = _create_recipe()
	check(SurfaceCache.read(recipe, _CACHE) == null, "Anfangs leer")
	var fresh: SurfaceImages = _create_images()
	SurfaceCache.write(recipe, fresh, _CACHE)
	var path: String = SurfaceCache.path_for(recipe, _CACHE)
	check(FileAccess.file_exists(path), "Datei angelegt")
	var cached: SurfaceImages = SurfaceCache.read(recipe, _CACHE)
	check(cached != null, "Datei gelesen")
	for index: int in 3:
		check(
			fresh.maps()[index].get_data() == cached.maps()[index].get_data(), "Bild %d" % index
		)
	check_equal(cached.average, fresh.average, "Mittlere Farbe")

	recipe.reach *= 2.0
	check(SurfaceCache.path_for(recipe, _CACHE) != path, "Geändertes Rezept, neuer Name")
	check(SurfaceCache.read(recipe, _CACHE) == null, "Alte Datei passt nicht mehr")
	SurfaceCache.write(recipe, fresh, _CACHE)
	check(not FileAccess.file_exists(path), "Veraltete Datei entfernt")


func test_damaged_cache_is_ignored() -> void:
	var recipe: SurfaceRecipe = _create_recipe()
	for content: String in ["", "zu kurz", "SURF und danach nur Unsinn"] as Array[String]:
		DirAccess.make_dir_recursive_absolute(_CACHE)
		var file: FileAccess = FileAccess.open_compressed(
			SurfaceCache.path_for(recipe, _CACHE), FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD
		)
		file.store_string(content)
		file.close()
		check(SurfaceCache.read(recipe, _CACHE) == null, "Verworfen: '%s'" % content)
