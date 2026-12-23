extends TestCase

const _CACHE: String = "user://test_surface_cache"
const _TEST_SIZE: int = 64


func _exit_tree() -> void:
	if DirAccess.dir_exists_absolute(_CACHE):
		for file_name: String in DirAccess.get_files_at(_CACHE):
			DirAccess.remove_absolute(_CACHE.path_join(file_name))
		DirAccess.remove_absolute(_CACHE)


func _create_recipe() -> SurfaceRecipe:
	var recipe: SurfaceRecipe = SurfaceRecipe.new(&"probe")
	recipe.resolution = _TEST_SIZE
	recipe.set_palette([Color.BLACK, Color.WHITE])
	recipe.layers = [NoiseLayer.fractal(6.0, 2, 1.0, 1.0).with_seed(7)]
	return recipe


func test_all_recipes_generate_valid_images() -> void:
	for recipe: SurfaceRecipe in SurfaceRecipes.all():
		recipe.resolution = _TEST_SIZE
		var images: SurfaceImages = SurfaceGenerator.generate(recipe)
		for image: Image in [images.albedo, images.normal, images.orm] as Array[Image]:
			check_equal(image.get_size(), Vector2i(_TEST_SIZE, _TEST_SIZE), "Größe %s" % recipe.id)
			check(image.has_mipmaps(), "Mipmaps %s" % recipe.id)


func test_generation_is_deterministic() -> void:
	var first: SurfaceImages = SurfaceGenerator.generate(_create_recipe())
	var second: SurfaceImages = SurfaceGenerator.generate(_create_recipe())
	check(first.albedo.get_data() == second.albedo.get_data(), "Gleiche Farbe")
	check(first.normal.get_data() == second.normal.get_data(), "Gleiche Normalen")


func test_normals_are_unit_length_and_average_up() -> void:
	var normal: Image = SurfaceGenerator.generate(_create_recipe()).normal
	var sum: Vector3 = Vector3.ZERO
	var worst: float = 0.0
	for y: int in _TEST_SIZE:
		for x: int in _TEST_SIZE:
			var color: Color = normal.get_pixel(x, y)
			var direction: Vector3 = Vector3(color.r, color.g, color.b) * 2.0 - Vector3.ONE
			worst = maxf(worst, absf(direction.length() - 1.0))
			sum += direction
	check(worst < 0.02, "Länge 1, größte Abweichung %f" % worst)
	check(sum.normalized().z > 0.999, "Im Mittel senkrecht")


func test_tiles_without_visible_seam() -> void:
	var recipe: SurfaceRecipe = _create_recipe()
	recipe.resolution = 128
	var albedo: Image = SurfaceGenerator.generate(recipe).albedo
	var inner: float = 0.0
	var seam: float = 0.0
	for y: int in 128:
		seam += absf(albedo.get_pixel(127, y).r - albedo.get_pixel(0, y).r)
		inner += absf(albedo.get_pixel(63, y).r - albedo.get_pixel(64, y).r)
	check(seam < inner * 3.0 + 1.0, "Sprung an der Naht %f, innen %f" % [seam, inner])


func test_cache_round_trip_and_invalidation() -> void:
	var recipe: SurfaceRecipe = _create_recipe()
	var fresh: SurfaceImages = SurfaceCache.load_or_generate(recipe, _CACHE)
	var path: String = SurfaceCache.path_for(recipe, _CACHE)
	check(FileAccess.file_exists(path), "Cache-Datei angelegt")
	var cached: SurfaceImages = SurfaceCache.load_or_generate(recipe, _CACHE)
	check(fresh.albedo.get_data() == cached.albedo.get_data(), "Farbe aus Cache")
	check(fresh.normal.get_data() == cached.normal.get_data(), "Normalen aus Cache")
	check(fresh.orm.get_data() == cached.orm.get_data(), "ORM aus Cache")

	recipe.relief *= 2.0
	check(SurfaceCache.path_for(recipe, _CACHE) != path, "Geändertes Rezept, neuer Name")
	SurfaceCache.load_or_generate(recipe, _CACHE)
	check(not FileAccess.file_exists(path), "Veraltete Datei entfernt")


func test_damaged_cache_is_rebuilt() -> void:
	var recipe: SurfaceRecipe = _create_recipe()
	var expected: SurfaceImages = SurfaceCache.load_or_generate(recipe, _CACHE)
	var path: String = SurfaceCache.path_for(recipe, _CACHE)
	var file: FileAccess = FileAccess.open_compressed(
		path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD
	)
	file.store_string("zu kurz")
	file.close()
	var rebuilt: SurfaceImages = SurfaceCache.load_or_generate(recipe, _CACHE)
	check(rebuilt.albedo.get_data() == expected.albedo.get_data(), "Neu berechnet")
