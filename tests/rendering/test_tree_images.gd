extends TestCase
## Prüft die Fernbilder der Bäume: Jede der acht Ansichten zeigt einen ganzen Baum.

const _CELLS: int = 4


func test_every_view_shows_a_whole_tree() -> void:
	await MaterialLibrary.shared().build(LoadProgress.new(), get_tree())
	var library: VegetationLibrary = await VegetationLibrary.build(get_tree())
	var images: Array[Image] = library.far_images()
	check_equal(images.size(), TreeSpecies.kind_count(), "Ein Bild je Exemplar")
	for kind: int in images.size():
		var image: Image = images[kind]
		if image.is_compressed():
			check(image.decompress() == OK, "Entpackt")
		var label: String = TreeSpecies.Id.find_key(TreeSpecies.species_of(kind))
		_check_views(label, image)


func _check_views(label: String, image: Image) -> void:
	var size: int = floori(image.get_width() / float(_CELLS))
	for number: int in _CELLS * _CELLS:
		var corner: Vector2i = Vector2i(number % _CELLS, floori(number / float(_CELLS))) * size
		var covered: int = 0
		var on_edge: int = 0
		for y: int in range(0, size, 4):
			for x: int in range(0, size, 4):
				if image.get_pixelv(corner + Vector2i(x, y)).a < 0.5:
					continue
				covered += 1
				if x == 0 or x == size - 4 or y == 0:
					on_edge += 1
		var share: float = covered * 16.0 / (size * size)
		check(share > 0.02 and share < 0.85, "%s, Ansicht %d: Deckung %.2f" % [label, number, share])
		check(on_edge <= 2, "%s, Ansicht %d ist angeschnitten" % [label, number])
