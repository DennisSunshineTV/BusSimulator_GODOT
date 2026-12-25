extends TestCase
## Laden und Entladen der Weltstücke und das Zusammenspiel feiner und grober Ebenen.


## Ebene ohne Inhalt; jeder Node merkt sich, welche seiner Kacheln ausgeblendet sind.
class PlainLayer:
	extends TileLayer

	func _init(p_radius: float, p_span: int) -> void:
		radius = p_radius
		span = p_span
		scales_with_quality = false

	func build(piece: Vector2i) -> Variant:
		return piece

	func instantiate(data: Variant) -> Node3D:
		return Node3D.new() if data != null else null

	func cover(node: Node3D, covered: int) -> void:
		node.set_meta(&"covered", covered)


const _AREA: Rect2 = Rect2(-4000.0, -4000.0, 8000.0, 8000.0)


func _settle(streamer: WorldStreamer, focus: Vector3) -> void:
	streamer.update_focus(focus)
	for _frame: int in 600:
		await get_tree().process_frame
		if streamer.is_idle():
			return
	check(false, "Nicht fertig geladen")


func test_pieces_know_their_tiles() -> void:
	var layer: TileLayer = PlainLayer.new(100.0, 4)
	check_equal(layer.piece_of(Vector2i(-1, 5)), Vector2i(-1, 1), "Stück einer Kachel")
	check_equal(layer.piece_of(Vector2i(-4, 3)), Vector2i(-1, 0), "Stück am Rand")
	for piece: Vector2i in [Vector2i(0, 0), Vector2i(-2, 3)] as Array[Vector2i]:
		var tiles: Array[Vector2i] = layer.tiles_of(piece)
		check_equal(tiles.size(), 16, "Kacheln je Stück")
		var area: Rect2 = WorldStreamer.tile_rect(tiles[0])
		for tile: Vector2i in tiles:
			check_equal(layer.piece_of(tile), piece, "Kachel %s" % tile)
			check_equal(layer.place_of(tile), tiles.find(tile), "Nummer von %s" % tile)
			area = area.merge(WorldStreamer.tile_rect(tile))
		check_equal(area, layer.rect_of(piece), "Fläche des Stücks")


## Jede Stelle zeigt genau eine Ebene: die feinste, die dort steht. Auch nach dem Entladen.
func test_every_place_shows_its_finest_layer() -> void:
	var far: TileLayer = PlainLayer.new(2500.0, 4)
	var middle: TileLayer = PlainLayer.new(1200.0, 2)
	var near: TileLayer = PlainLayer.new(500.0, 1)
	middle.replaces = far
	near.replaces = middle
	var layers: Array[TileLayer] = [near, far, middle]
	var streamer: WorldStreamer = WorldStreamer.new()
	streamer.follow = func() -> Vector3: return Vector3.INF
	add_child(streamer)
	streamer.setup(_AREA, layers)
	for focus: Vector3 in [
		Vector3(10.0, 0.0, 10.0), Vector3(900.0, 0.0, -300.0), Vector3(-1700.0, 0.0, 1500.0)
	] as Array[Vector3]:
		await _settle(streamer, focus)
		# Je Kachel die sichtbaren Ebenen und die feinste, die geladen ist.
		var shown: Dictionary[Vector2i, Array] = {}
		var finest: Dictionary[Vector2i, int] = {}
		var wrong: int = 0
		for index: int in layers.size():
			var layer: TileLayer = layers[index]
			var pieces: Dictionary = streamer._entries[index]
			for piece: Vector2i in pieces:
				var covered: int = (pieces[piece] as WorldStreamer.Entry).node.get_meta(&"covered")
				for tile: Vector2i in layer.tiles_of(piece):
					if not finest.has(tile):
						finest[tile] = layer.span
						shown[tile] = []
					finest[tile] = mini(finest[tile], layer.span)
					if covered >> layer.place_of(tile) & 1 == 0:
						shown[tile].append(layer.span)
				var gap: float = layer.rect_of(piece).get_center().distance_to(Vector2(focus.x, focus.z))
				check(gap < layer.radius + 120.0 + 182.0 * layer.span, "Entladen: %s, %.0f m" % [piece, gap])
		check(finest.values().count(1) > 12, "Nahe Kacheln: %d" % finest.values().count(1))
		check(finest.values().count(2) > 30, "Mittlere Kacheln: %d" % finest.values().count(2))
		for tile: Vector2i in finest:
			wrong += 0 if shown[tile] == [finest[tile]] else 1
		check_equal(wrong, 0, "Kacheln mit falscher Ebene bei %s" % focus)
	streamer.free()


func test_nothing_is_loaded_beyond_the_world() -> void:
	var layer: TileLayer = PlainLayer.new(3000.0, 4)
	var streamer: WorldStreamer = WorldStreamer.new()
	streamer.follow = func() -> Vector3: return Vector3.INF
	add_child(streamer)
	streamer.setup(_AREA, [layer] as Array[TileLayer])
	await _settle(streamer, Vector3(3900.0, 0.0, 3900.0))
	var pieces: Dictionary = streamer._entries[0]
	check(not pieces.is_empty(), "Stücke am Rand")
	for piece: Vector2i in pieces:
		check(_AREA.intersects(layer.rect_of(piece)), "Stück %s liegt außerhalb" % piece)
	streamer.free()


## Zusammengefasst steht jeder Punkt da, wo er in der einzelnen Kachel stand.
func test_merged_terrain_equals_its_tiles() -> void:
	var world: WorldData = load(WorldData.PATH)
	var material: ShaderMaterial = ShaderMaterial.new()
	var source: TerrainLayer = TerrainLayer.new(world, material, 8, 12000.0)
	var merged: MergedLayer = MergedLayer.new(source, world.bounds(), 4)
	var piece: Vector2i = merged.piece_of(WorldStreamer.tile_of(Vector2(-300.0, -190.0)))
	var surfaces: Dictionary[ShaderMaterial, SurfaceBuilder] = {}
	var origin: Vector2 = merged.rect_of(piece).position
	var tiles: Array[Vector2i] = merged.tiles_of(piece)
	for number: int in tiles.size():
		source.extend(surfaces, tiles[number], origin)
		surfaces[material].assign_tile(number)
	var whole: SurfaceBuilder = surfaces[material]
	check_equal(whole.tiles.size(), whole.vertices.size(), "Jeder Punkt kennt seine Kachel")
	var wrong: int = 0
	for index: int in whole.vertices.size():
		var place: Vector2 = origin + Vector2(whole.vertices[index].x, whole.vertices[index].z)
		var tile: Vector2i = tiles[roundi(whole.tiles[index])]
		wrong += 0 if WorldStreamer.tile_rect(tile).grow(0.01).has_point(place) else 1
	check_equal(wrong, 0, "Punkte außerhalb ihrer Kachel")
	for index: int in range(0, whole.indices.size(), 3):
		var owner_tile: float = whole.tiles[whole.indices[index]]
		wrong += 0 if whole.tiles[whole.indices[index + 1]] == owner_tile \
			and whole.tiles[whole.indices[index + 2]] == owner_tile else 1
	check_equal(wrong, 0, "Dreiecke über Kachelgrenzen")
	var single: SurfaceBuilder = source.build_surface(tiles[5])
	var offset: Vector2 = WorldStreamer.tile_rect(tiles[5]).position - origin
	var first: int = whole.tiles.find(5.0)
	for index: int in single.vertices.size():
		var expected: Vector3 = single.vertices[index] + Vector3(offset.x, 0.0, offset.y)
		wrong += 0 if whole.vertices[first + index].is_equal_approx(expected) else 1
	check_equal(wrong, 0, "Verschobene Punkte")


func test_shader_variants_are_shared() -> void:
	var shader: Shader = load("res://src/world/terrain/terrain.gdshader")
	var variant: Shader = ShaderVariant.of(shader, ShaderVariant.MERGED)
	check(variant != shader and variant == ShaderVariant.of(shader, ShaderVariant.MERGED), "Ein Objekt")
	check(variant.code.contains("#define FROM_MERGED\n"), "Weiche gesetzt")
	check(MergedLayer.is_merged_shader(shader), "Gelände lässt sich zusammenfassen")
	for part: String in variant.code.split("#include \"").slice(1):
		check(part.begins_with("res://") and not part.contains("//res://"), "Pfad: " + part.get_slice("\"", 0))
		check(FileAccess.file_exists(part.get_slice("\"", 0)), "Datei: " + part.get_slice("\"", 0))
