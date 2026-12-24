extends TestCase
## Prüft die Formwerkzeuge: Alle Flächen sollen von außen sichtbar und geschlossen sein.


func _check_facing(what: String, build: Callable) -> void:
	var surface: SurfaceBuilder = SurfaceBuilder.new()
	build.call(surface)
	check(surface.indices.size() > 0, "%s hat Dreiecke" % what)
	check_equal(MeshCheck.flipped_share(surface), 0.0, "%s: Flächen zeigen nach außen" % what)


func test_solid_shapes_face_outwards() -> void:
	var white: Color = Color.WHITE
	var here: Transform3D = Transform3D.IDENTITY
	_check_facing("Quader", func(t: SurfaceBuilder) -> void: t.add_box(Vector3.ZERO, Basis.IDENTITY))
	_check_facing("Rohr", func(t: SurfaceBuilder) -> void: t.add_tube(Vector3.ZERO, Vector3.UP, 0.1, 0.1, 8))
	_check_facing(
		"Gerundeter Quader", func(t: SurfaceBuilder) -> void: ShapeKit.rounded_box(t, here, Vector3.ONE, 0.1, white)
	)
	_check_facing("Scheibe", func(t: SurfaceBuilder) -> void: ShapeKit.disc(t, here, 1.0, 12, white))
	_check_facing(
		"Drehkörper",
		func(t: SurfaceBuilder) -> void: ShapeKit.lathe(t, here, [Vector2(0, 1), Vector2(1, 0.5), Vector2(1, 0)], 12, white)
	)
	_check_facing(
		"Gebogenes Rohr",
		func(t: SurfaceBuilder) -> void: ShapeKit.pipe(t, [Vector3.ZERO, Vector3(0, 1, 0), Vector3(1, 2, 0)], 0.1, 8, white)
	)
	_check_facing(
		"Ring",
		func(t: SurfaceBuilder) -> void:
			ShapeKit.pipe(t, [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD], 0.1, 8, white, true)
	)
	_check_facing(
		"Weicher Körper", func(t: SurfaceBuilder) -> void: SurfaceKit.pebble(t, here, Vector3(1.0, 2.0, 0.5), 4.0, white)
	)


func test_pebble_fills_its_size() -> void:
	var surface: SurfaceBuilder = SurfaceBuilder.new()
	var size: Vector3 = Vector3(0.4, 1.2, 0.8)
	SurfaceKit.pebble(surface, Transform3D.IDENTITY, size, 5.0, Color.WHITE)
	var bounds: AABB = AABB(surface.vertices[0], Vector3.ZERO)
	for place: Vector3 in surface.vertices:
		bounds = bounds.expand(place)
	check(bounds.size.distance_to(size) < 0.01, "Maße des weichen Körpers: %s" % bounds.size)


func test_curves_pass_their_points_without_overshoot() -> void:
	var points: PackedVector2Array = [Vector2(0, 0), Vector2(1, 1), Vector2(2, 1), Vector2(3, 0.2)]
	for point: Vector2 in points:
		check_near(SurfaceKit.curve_at(points, point.x), point.y, 0.0001, "Kurve trifft den Stützpunkt")
	for step: int in 31:
		var value: float = SurfaceKit.curve_at(points, step * 0.1)
		check(value >= 0.0 and value <= 1.0, "Kurve schwingt nicht über: %.3f" % value)
	var path: PackedVector3Array = [Vector3.ZERO, Vector3.RIGHT, Vector3(2, 1, 0)]
	check(SurfaceKit.path_at(path, 0.5).distance_to(Vector3.RIGHT) < 0.0001, "Bahn trifft den mittleren Punkt")
	check(SurfaceKit.path_at(path, 1.0).distance_to(path[2]) < 0.0001, "Bahn endet am letzten Punkt")
