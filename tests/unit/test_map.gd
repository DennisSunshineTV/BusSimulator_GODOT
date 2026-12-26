extends TestCase
## Prüft die Karte der Spielwelt: Daten, vereinfachte Linien und die Ansicht.


func test_map_matches_the_world() -> void:
	var world: WorldData = load(WorldData.PATH)
	var map: MapData = MapData.shared()
	check(map.bounds.encloses(world.bounds().grow(1000.0)), "Die Karte reicht über die Spielwelt hinaus")
	var cells: Vector2i = Vector2i((map.bounds.size / world.grid_step).round()) + Vector2i.ONE
	check_equal(map.ground.get_size(), cells, "Raster der Bodenarten")
	for number: int in 200:
		var place: Vector2 = Vector2(-4000.0 + number * 40.0, sin(number * 0.7) * 2400.0)
		var cell: Vector2i = Vector2i(((place - map.bounds.position) / world.grid_step).round())
		var kind: int = roundi(map.ground.get_pixelv(cell).r * 255.0)
		check_equal(kind, world.ground_at(map.bounds.position + cell * world.grid_step), "Bodenart bei %s" % place)
	for village: String in ["Ochtendung", "Bassenheim", "Plaidt", "Mülheim-Kärlich"] as Array[String]:
		check(village in map.place_names, "%s steht auf der Karte" % village)
	check_equal(map.place_names.size(), map.place_centers.size(), "Jeder Ort hat eine Stelle")
	for mesh: ArrayMesh in [map.lines, map.buildings, map.walls] as Array[ArrayMesh]:
		check(mesh.surface_get_array_len(0) > 10000, "Mesh mit %d Punkten" % mesh.surface_get_array_len(0))
	for route: LineRoute in LineNetwork.shared().routes:
		check(map.bounds.encloses(MapView.area_of(route)), "%s liegt auf der Karte" % route.title())


func test_lines_are_simplified_without_drifting() -> void:
	const TOLERANCE: float = 0.35
	var curve: PackedVector2Array = []
	for step: int in 400:
		curve.append(Vector2(step, sin(step * 0.02) * 40.0))
	var simple: PackedVector2Array = MapBuilder.simplified(curve, TOLERANCE)
	check(simple.size() < 60, "Nur noch %d von %d Punkten" % [simple.size(), curve.size()])
	check(simple[0] == curve[0] and simple[-1] == curve[-1], "Enden bleiben")
	var farthest: float = 0.0
	for point: Vector2 in curve:
		var closest: float = INF
		for index: int in simple.size() - 1:
			closest = minf(closest, point.distance_to(
				Geometry2D.get_closest_point_to_segment(point, simple[index], simple[index + 1])
			))
		farthest = maxf(farthest, closest)
	check(farthest <= TOLERANCE + 0.001, "Größte Abweichung %.2f m" % farthest)


func test_line_mesh_closes_corners() -> void:
	var square: PackedVector2Array = [Vector2.ZERO, Vector2(10.0, 0.0), Vector2(10.0, 10.0), Vector2(0.0, 10.0)]
	var open: LineMesh = LineMesh.new()
	open.add(square, 1.0, 0)
	var closed: LineMesh = LineMesh.new()
	closed.add(square, 1.0, 0, true)
	check_equal(open.create().surface_get_array_len(0), 8, "Zwei Punkte je Ecke")
	check_equal(closed.create().surface_get_array_len(0), 10, "Geschlossen kehrt die Linie zum Anfang zurück")
	var sides: PackedVector2Array = closed.create().surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	for side: Vector2 in sides:
		check_near(side.length(), sqrt(2.0), 0.001, "Gehrung am rechten Winkel")
	var nothing: LineMesh = LineMesh.new()
	nothing.add([Vector2.ONE, Vector2.ONE], 1.0, 0)
	check(nothing.is_empty(), "Doppelte Punkte ergeben keine Linie")


func test_view_places_world_points() -> void:
	const MARGIN: float = 20.0
	var view: MapView = MapView.new()
	view.size = Vector2(600.0, 400.0)
	view.shows_names = true
	add_child(view)
	var route: LineRoute = LineNetwork.shared().routes[0]
	view.show_route(route, UiStyle.line_color(route.line))
	var area: Rect2 = MapView.area_of(route)
	view.fit(area, MARGIN)
	check(view.to_view(area.get_center()).distance_to(view.size * 0.5) < 0.1, "Mitte der Linie in Bildmitte")
	var window: Rect2 = Rect2(Vector2.ZERO, view.size).grow(0.1 - MARGIN)
	check(window.has_point(view.to_view(area.position)), "Linke obere Ecke im Bild")
	check(window.has_point(view.to_view(area.end)), "Rechte untere Ecke im Bild")
	view.turn = PI * 0.5
	view.refresh()
	var north: Vector2 = view.to_view(area.get_center() + Vector2.UP * 100.0) - view.size * 0.5
	check(north.x > 0.0 and absf(north.y) < 0.1, "Gedreht liegt Norden rechts")
	await get_tree().process_frame
	# Ein Fenster ohne Ausdehnung darf nichts verstellen.
	var zoom: float = view.zoom
	view.size = Vector2.ZERO
	view.fit(area, MARGIN)
	await get_tree().process_frame
	check_equal(view.zoom, zoom, "Maßstab bleibt")
	view.queue_free()


## Das Menü schiebt die Karte herein; die Shader brauchen dann die neue Lage.
func test_window_follows_a_sliding_menu() -> void:
	var drawer: Control = Control.new()
	add_child(drawer)
	var view: MapView = MapView.new()
	view.size = Vector2(600.0, 400.0)
	drawer.add_child(view)
	await get_tree().process_frame
	drawer.position.x = 120.0
	await get_tree().process_frame
	for part: Node in view.get_child(0).get_children():
		var window: Vector4 = ((part as MeshInstance2D).material as ShaderMaterial).get_shader_parameter(&"window")
		check_near(window.x, 420.0, 0.5, "Mitte des Fensters")
	drawer.queue_free()
