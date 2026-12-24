extends TestCase
## Prüft die auf der Grafikkarte berechneten Oberflächen.

const _SIZE: int = 256


func _forge(recipe: SurfaceRecipe) -> Array[Image]:
	recipe.resolution = _SIZE
	var workshop: TextureForge = TextureForge.open()
	var maps: Array[Image] = workshop.forge(recipe)
	workshop.close()
	return maps


func test_all_surfaces_are_plausible() -> void:
	var workshop: TextureForge = TextureForge.open()
	check(workshop != null, "Rendergerät verfügbar")
	for recipe: SurfaceRecipe in SurfaceRecipes.all():
		recipe.resolution = _SIZE
		var maps: Array[Image] = workshop.forge(recipe)
		for map: Image in maps:
			check_equal(map.get_size(), Vector2i(_SIZE, _SIZE), "Größe %s" % recipe.id)
			check(map.has_mipmaps(), "Mipmaps %s" % recipe.id)
		_check_colors(recipe, maps[0])
		_check_normals(recipe, maps[1])
	workshop.close()


## Natürliche Stoffe werfen zwischen 2 % (Kohle) und 80 % (Schnee) des Lichts zurück.
func _check_colors(recipe: SurfaceRecipe, albedo: Image) -> void:
	var sum: float = 0.0
	var spread: float = 0.0
	var before: float = -1.0
	for y: int in range(0, _SIZE, 4):
		for x: int in range(0, _SIZE, 4):
			var light: float = albedo.get_pixel(x, y).srgb_to_linear().get_luminance()
			sum += light
			spread += absf(light - before) if before >= 0.0 else 0.0
			before = light
	var mean: float = sum / (_SIZE * _SIZE / 16.0)
	check(mean > 0.015 and mean < 0.8, "Helligkeit %s: %.3f" % [recipe.id, mean])
	check(spread > 0.0, "%s ist nicht einfarbig" % recipe.id)
	var smallest: PackedByteArray = albedo.get_data().slice(-4)
	var average: float = Color8(smallest[0], smallest[1], smallest[2]).srgb_to_linear().get_luminance()
	check_near(average, mean, mean * 0.12 + 0.01, "Mittelwert der Mipmaps %s" % recipe.id)


func _check_normals(recipe: SurfaceRecipe, normal: Image) -> void:
	var sum: Vector3 = Vector3.ZERO
	var worst: float = 0.0
	for y: int in range(0, _SIZE, 2):
		for x: int in range(0, _SIZE, 2):
			var color: Color = normal.get_pixel(x, y)
			var direction: Vector3 = Vector3(color.r, color.g, color.b) * 2.0 - Vector3.ONE
			worst = maxf(worst, absf(direction.length() - 1.0))
			sum += direction
	check(worst < 0.02, "Normalen %s: Abweichung %.3f" % [recipe.id, worst])
	check(sum.normalized().z > 0.99, "Normalen %s im Mittel senkrecht" % recipe.id)


## Über die Kachelgrenze ändert sich die Helligkeit nicht stärker als zwischen anderen
## Nachbarspalten. Ausgenommen sind Stoffe, deren Fuge absichtlich auf der Grenze liegt.
func test_surfaces_tile_without_seam() -> void:
	const SIZE: int = 1024
	const COLUMNS: int = 32
	var workshop: TextureForge = TextureForge.open()
	for recipe: SurfaceRecipe in SurfaceRecipes.all():
		if recipe.id in [
			SurfaceRecipes.CONCRETE, SurfaceRecipes.ROOF_TILES, SurfaceRecipes.COBBLE,
			SurfaceRecipes.SIDEWALK, SurfaceRecipes.PAVING, SurfaceRecipes.BRICK
		]:
			continue
		recipe.resolution = SIZE
		var data: PackedByteArray = workshop.forge(recipe)[0].get_data()
		var inside: float = 0.0
		for column: int in range(1, COLUMNS):
			var at: int = roundi(column * SIZE / float(COLUMNS))
			inside += _step_between(data, SIZE, at, at + 1) / (COLUMNS - 1)
		var seam: float = _step_between(data, SIZE, SIZE - 1, 0)
		check(seam < inside * 1.4, "Naht %s: %.4f, innen %.4f" % [recipe.id, seam, inside])
	workshop.close()


static func _step_between(data: PackedByteArray, size: int, left: int, right: int) -> float:
	var sum: int = 0
	for y: int in size:
		sum += absi(data[(y * size + left) * 4 + 1] - data[(y * size + right) * 4 + 1])
	return sum / 255.0 / size


func test_forging_is_deterministic() -> void:
	var recipe: SurfaceRecipe = SurfaceRecipes.all()[0]
	var first: Array[Image] = _forge(recipe)
	var second: Array[Image] = _forge(recipe)
	for index: int in first.size():
		check(first[index].get_data() == second[index].get_data(), "Gleiches Bild %d" % index)
