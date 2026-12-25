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


## Die Fassung für die Ferne hat denselben Umriss, aber weniger Dreiecke.
func test_coarse_shapes_keep_their_outline() -> void:
	var white: Color = Color.WHITE
	var here: Transform3D = Transform3D.IDENTITY
	var shapes: Dictionary[String, Callable] = {
		"Kasten": func(t: SurfaceBuilder) -> void: t.add_box(Vector3.ZERO, Basis.from_scale(Vector3(0.5, 0.4, 0.3))),
		"Brett": func(t: SurfaceBuilder) -> void: t.add_box(Vector3.ZERO, Basis.from_scale(Vector3(0.9, 0.02, 0.1))),
		"Leiste": func(t: SurfaceBuilder) -> void: t.add_box(Vector3.ZERO, Basis.from_scale(Vector3(0.02, 1.0, 0.02))),
		"Pfosten": func(t: SurfaceBuilder) -> void: t.add_tube(Vector3.ZERO, Vector3.UP * 2.0, 0.03, 0.03, 8),
		"Fass": func(t: SurfaceBuilder) -> void: t.add_tube(Vector3.ZERO, Vector3.UP, 0.4, 0.4, 24),
		"Schale": func(t: SurfaceBuilder) -> void:
			ShapeKit.lathe(t, here, [Vector2(0, 1), Vector2(1, 0.5), Vector2(1, 0)], 32, white),
		"Bogen": func(t: SurfaceBuilder) -> void:
			var outline: PackedVector2Array = [Vector2(-0.5, 0.0)]
			for step: int in 13:
				outline.append(Vector2(-cos(step / 12.0 * PI) * 0.5, 1.0 + sin(step / 12.0 * PI) * 0.5))
			outline.append(Vector2(0.5, 0.0))
			t.add_polygon(outline, here, white),
	}
	for label: String in shapes:
		var fine: SurfaceBuilder = SurfaceBuilder.new()
		shapes[label].call(fine)
		for is_two_sided: bool in [false, true] as Array[bool]:
			var coarse: SurfaceBuilder = CoarseBuilder.new(is_two_sided)
			shapes[label].call(coarse)
			check(
				coarse.indices.size() > 0 and coarse.indices.size() < fine.indices.size(),
				"%s: %d statt %d Ecken" % [label, coarse.indices.size(), fine.indices.size()]
			)
			var wanted: AABB = fine.bounds()
			var found: AABB = coarse.bounds()
			var gap: Vector3 = (found.position - wanted.position).abs().max((found.end - wanted.end).abs())
			check(gap[gap.max_axis_index()] < 0.08, "%s: Umriss weicht um %s ab" % [label, gap])


## Zu Kleines fällt weg, statt aus der Ferne zu flimmern.
func test_coarse_shapes_drop_trifles() -> void:
	var coarse: SurfaceBuilder = CoarseBuilder.new(false)
	coarse.add_box(Vector3.ZERO, Basis.from_scale(Vector3.ONE * 0.03))
	coarse.add_tube(Vector3.ZERO, Vector3.UP, 0.005, 0.005, 6)
	coarse.add_polygon(
		[Vector2.ZERO, Vector2(0.0, 0.02), Vector2(0.5, 0.02), Vector2(0.5, 0.0)], Transform3D.IDENTITY, Color.WHITE
	)
	check(coarse.is_empty(), "Übrig: %d Ecken" % coarse.indices.size())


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
