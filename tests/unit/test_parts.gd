extends TestCase
## Vorgefertigte Bauteile: Ablage der Exemplare und Aufteilung in Splitter.

const _SHADER: Shader = preload("res://src/rendering/weather/weathered.gdshader")


func test_batches_keep_place_and_color() -> void:
	var batches: PartBatches = PartBatches.new()
	var at: Transform3D = Transform3D(
		Basis(Vector3.UP, 0.7).scaled(Vector3(1.0, 2.0, 0.5)), Vector3(3.0, 4.0, 5.0)
	)
	batches.place(1, Transform3D.IDENTITY, Color.WHITE)
	batches.place(1, at, Color(0.25, 0.5, 0.75))
	batches.place(0, at, Color.BLACK)
	check_equal(batches.buffers.size(), 2, "Eine Liste je Teil")
	var expected: PackedFloat32Array = []
	for row: int in 3:
		expected.append_array([at.basis.x[row], at.basis.y[row], at.basis.z[row], at.origin[row]])
	expected.append_array([0.25, 0.5, 0.75, 0.0])
	check_equal(
		batches.buffers[1].slice(PartBatches.STRIDE), expected, "Lage und Farbe zeilenweise abgelegt"
	)


func test_directions_survive_packing() -> void:
	var worst: float = 0.0
	for step: int in 2000:
		var height: float = 1.0 - 2.0 * step / 1999.0
		var angle: float = step * 2.399963
		var ring: float = sqrt(maxf(1.0 - height * height, 0.0))
		var direction: Vector3 = Vector3(cos(angle) * ring, height, sin(angle) * ring)
		var code: float = PartCorners.pack(direction)
		# Der Wert reist als 32-Bit-Gleitkommazahl.
		check_equal(PackedFloat32Array([code])[0], code, "Ganzzahlig darstellbar")
		worst = maxf(worst, PartCorners.unpack(code).angle_to(direction))
	check(worst < 0.001, "Größte Abweichung %.5f rad" % worst)
	for axis: Vector3 in [
		Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK
	] as Array[Vector3]:
		check(PartCorners.unpack(PartCorners.pack(axis)).is_equal_approx(axis), "Achse %s" % axis)


## Ein Teil mit mehr Dreiecken, als in einen Splitter passen, wird aufgeteilt und aufgefüllt.
func test_parts_are_split_into_splinters() -> void:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _SHADER
	var atlas: PartAtlas = PartAtlas.new(8)
	var small: SurfaceBuilder = SurfaceBuilder.new()
	small.add_box(Vector3.ZERO, Basis.IDENTITY)
	var large: SurfaceBuilder = SurfaceBuilder.new()
	for number: int in 3:
		large.add_box(Vector3(number * 3.0, 0.0, 0.0), Basis.IDENTITY)
	check_equal(atlas.add({ material: small }), 0, "Erste Nummer")
	check_equal(atlas.add({ material: large }), 1, "Zweite Nummer")
	atlas.finish()
	check(
		atlas.bounds_of(1).is_equal_approx(AABB(Vector3(-1, -1, -1), Vector3(8, 2, 2))),
		"Umfang %s" % atlas.bounds_of(1)
	)
	var batches: PartBatches = PartBatches.new()
	batches.place(0, Transform3D.IDENTITY, Color.WHITE)
	batches.place(1, Transform3D(Basis.IDENTITY, Vector3(20.0, 0.0, 9.0)), Color.WHITE)
	batches.place(1, Transform3D(Basis.IDENTITY, Vector3(40.0, 0.0, 9.0)), Color.WHITE)
	var drawn: Array[PartAtlas.Batch] = atlas.collect(batches.buffers)
	check_equal(drawn.size(), 1, "Ein Zeichenaufruf je Material")
	# 12 Dreiecke brauchen 2 Splitter zu 8, 36 Dreiecke brauchen 5.
	check_equal(drawn[0].instances.instance_count, 2 + 2 * 5, "Exemplare")
	var area: AABB = drawn[0].instances.custom_aabb
	check(area.has_point(Vector3(-1, 0, 0)) and area.has_point(Vector3(47, 0, 9)), "Sichtquader %s" % area)


func test_expanding_numbers_every_splinter() -> void:
	var source: PackedFloat32Array = []
	for number: int in 2:
		for value: int in PartBatches.STRIDE:
			source.append(number * 100.0 + value)
	var span: PartAtlas.Span = PartAtlas.Span.new()
	span.first = 5
	span.count = 3
	var result: PackedFloat32Array = PartAtlas.expand(source, span)
	check_equal(result.size(), 3 * source.size(), "Jedes Exemplar je Splitter")
	var numbers: Array[float] = []
	for at: int in range(0, result.size(), PartBatches.STRIDE):
		numbers.append(result[at + PartBatches.STRIDE - 1])
	check_equal(numbers, [5.0, 5.0, 6.0, 6.0, 7.0, 7.0] as Array[float], "Nummern")
	check_equal(result[PartBatches.STRIDE], 100.0, "Lage bleibt erhalten")


## Kleinteile stehen je Viertel der Kachel für sich, werfen keinen Schatten und enden früh.
func test_fine_parts_end_early() -> void:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _SHADER
	var atlas: PartAtlas = PartAtlas.new()
	var shape: SurfaceBuilder = SurfaceBuilder.new()
	shape.add_box(Vector3.ZERO, Basis.from_scale(Vector3.ONE * 0.1))
	atlas.add({ material: shape }, PartAtlas.Role.FINE)
	atlas.add({ material: shape }, PartAtlas.Role.FLAT)
	atlas.finish()
	var batches: PartBatches = PartBatches.new()
	for place: Vector3 in [
		Vector3(10, 0, 10), Vector3(12, 0, 14), Vector3(200, 0, 10), Vector3(200, 0, 220)
	] as Array[Vector3]:
		batches.place(0, Transform3D(Basis.IDENTITY, place), Color.WHITE)
	batches.place(1, Transform3D.IDENTITY, Color.WHITE)
	var parent: Node3D = Node3D.new()
	PartAtlas.add_nodes(parent, atlas.collect(batches.buffers))
	check_equal(parent.get_child_count(), 4, "Drei Viertel und die flachen Teile")
	for node: MultiMeshInstance3D in parent.get_children():
		check_equal(
			node.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Ohne Schatten"
		)
	var ends: Array[Node] = parent.get_children().filter(
		func(node: MultiMeshInstance3D) -> bool: return node.visibility_range_end > 0.0
	)
	check_equal(ends.size(), 3, "Kleinteile mit Sichtgrenze")
	for node: MultiMeshInstance3D in ends:
		var reach: float = node.visibility_range_end - PartAtlas.FINE_RANGE
		check(reach > 0.0 and reach < 30.0, "Zuschlag für die Ausdehnung: %.1f m" % reach)
	parent.free()
