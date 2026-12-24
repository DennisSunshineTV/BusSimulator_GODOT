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
		_check_normals(recipe, maps[0], maps[1])
		if recipe.is_cutout:
			_check_cover(recipe, maps[0])
	workshop.close()


## Freigestellte Pflanzen behalten auch in kleinen Mipstufen ihre Deckung.
func _check_cover(recipe: SurfaceRecipe, albedo: Image) -> void:
	const LEVEL: int = 3
	var small: Image = albedo.duplicate()
	small.clear_mipmaps()
	var shares: PackedFloat32Array = []
	var levels: Array[Image] = [small, Image.create_from_data(
		_SIZE >> LEVEL, _SIZE >> LEVEL, false, albedo.get_format(),
		albedo.get_data().slice(albedo.get_mipmap_offset(LEVEL), albedo.get_mipmap_offset(LEVEL + 1))
	)]
	for image: Image in levels:
		var covered: int = 0
		for y: int in image.get_height():
			for x: int in image.get_width():
				covered += 1 if image.get_pixel(x, y).a > 0.45 else 0
		shares.append(covered / float(image.get_width() * image.get_height()))
	check(shares[0] > 0.015 and shares[0] < 0.7, "Deckung %s: %.3f" % [recipe.id, shares[0]])
	check(
		shares[1] > shares[0] * 0.5 and shares[1] < shares[0] * 1.8,
		"Deckung %s in Stufe %d: %.3f statt %.3f" % [recipe.id, LEVEL, shares[1], shares[0]]
	)


## Natürliche Stoffe werfen zwischen 2 % (Kohle) und 80 % (Schnee) des Lichts zurück.
func _check_colors(recipe: SurfaceRecipe, albedo: Image) -> void:
	var sum: float = 0.0
	var weight: float = 0.0
	var spread: float = 0.0
	var before: float = -1.0
	for y: int in range(0, _SIZE, 2):
		for x: int in range(0, _SIZE, 2):
			var color: Color = albedo.get_pixel(x, y)
			var light: float = color.srgb_to_linear().get_luminance()
			sum += light * color.a
			weight += color.a
			spread += absf(light - before) if before >= 0.0 else 0.0
			before = light
	var mean: float = sum / weight
	check(mean > 0.015 and mean < 0.8, "Helligkeit %s: %.3f" % [recipe.id, mean])
	check(spread > 0.0, "%s ist nicht einfarbig" % recipe.id)
	var smallest: PackedByteArray = albedo.get_data().slice(-4)
	var average: float = Color8(smallest[0], smallest[1], smallest[2]).srgb_to_linear().get_luminance()
	check_near(average, mean, mean * 0.12 + 0.01, "Mittelwert der Mipmaps %s" % recipe.id)


## Bei freigestellten Bildern zählen nur die deckenden Stellen.
func _check_normals(recipe: SurfaceRecipe, albedo: Image, normal: Image) -> void:
	var sum: Vector3 = Vector3.ZERO
	var worst: float = 0.0
	for y: int in range(0, _SIZE, 2):
		for x: int in range(0, _SIZE, 2):
			if albedo.get_pixel(x, y).a < 0.99:
				continue
			var color: Color = normal.get_pixel(x, y)
			var direction: Vector3 = Vector3(color.r, color.g, color.b) * 2.0 - Vector3.ONE
			worst = maxf(worst, absf(direction.length() - 1.0))
			sum += direction
	check(worst < 0.02, "Normalen %s: Abweichung %.3f" % [recipe.id, worst])
	var upright: float = 0.8 if recipe.is_cutout else 0.99
	check(sum.normalized().z > upright, "Normalen %s im Mittel senkrecht" % recipe.id)


## Über die Kachelgrenze ändert sich die Helligkeit nicht stärker als zwischen anderen
## Nachbarspalten. Ausgenommen sind Stoffe, deren Fuge absichtlich auf der Grenze liegt.
func test_surfaces_tile_without_seam() -> void:
	const SIZE: int = 1024
	const COLUMNS: int = 32
	var workshop: TextureForge = TextureForge.open()
	for recipe: SurfaceRecipe in SurfaceRecipes.all():
		if recipe.is_cutout or recipe.id in [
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
