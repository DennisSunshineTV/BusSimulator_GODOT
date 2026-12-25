extends TestCase
## Vorgefertigte Bauteile: Ablage der Exemplare, Aufteilung in Splitter und Formen je Entfernung.

const _SHADER: Shader = preload("res://src/rendering/weather/weathered.gdshader")


static func _material() -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _SHADER
	return material


static func _box(size: float = 1.0) -> SurfaceBuilder:
	var shape: SurfaceBuilder = SurfaceBuilder.new()
	shape.add_box(Vector3.ZERO, Basis.from_scale(Vector3.ONE * size))
	return shape


static func _is_shadow(batch: PartSorter.Batch) -> bool:
	return batch.shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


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
	var material: ShaderMaterial = _material()
	var atlas: PartAtlas = PartAtlas.new(8)
	var large: SurfaceBuilder = SurfaceBuilder.new()
	for number: int in 3:
		large.add_box(Vector3(number * 3.0, 0.0, 0.0), Basis.IDENTITY)
	check_equal(atlas.add({ material: _box() }), 0, "Erste Nummer")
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
	var drawn: Array[PartSorter.Batch] = PartSorter.collect_whole(atlas, batches.buffers)
	check_equal(drawn.map(_is_shadow), [false, true], "Ein Zeichenaufruf fürs Bild, einer für Schatten")
	for batch: PartSorter.Batch in drawn:
		# 12 Dreiecke brauchen 2 Splitter zu 8, 36 Dreiecke brauchen 5.
		check_equal(batch.instances.instance_count, 2 + 2 * 5, "Exemplare")
		var area: AABB = batch.instances.custom_aabb
		check(
			area.has_point(Vector3(-1, 0, 0)) and area.has_point(Vector3(47, 0, 9)), "Sichtquader %s" % area
		)


func test_expanding_numbers_every_splinter() -> void:
	var source: PackedFloat32Array = []
	for number: int in 2:
		for value: int in PartBatches.STRIDE:
			source.append(number * 100.0 + value)
	var span: PartAtlas.Span = PartAtlas.Span.new()
	span.first = 5
	span.count = 3
	var result: PackedFloat32Array = PartSorter.expand(source.duplicate(), span)
	check_equal(result.size(), 3 * source.size(), "Jedes Exemplar je Splitter")
	check_equal(_numbers(result), [5.0, 5.0, 6.0, 6.0, 7.0, 7.0] as Array[float], "Nummern")
	check_equal(result[PartBatches.STRIDE], 100.0, "Lage bleibt erhalten")
	check_equal(
		_numbers(PartSorter.expand(source, span, true)), [-6.0, -6.0, -7.0, -7.0, -8.0, -8.0] as Array[float],
		"Nummern von Kleinteilen"
	)


static func _numbers(values: PackedFloat32Array) -> Array[float]:
	var numbers: Array[float] = []
	for at: int in range(PartBatches.STRIDE - 1, values.size(), PartBatches.STRIDE):
		numbers.append(values[at])
	return numbers


## Kleinteile stehen je Viertel der Kachel für sich, werfen keinen Schatten und enden früh.
func test_fine_parts_end_early() -> void:
	var material: ShaderMaterial = _material()
	var atlas: PartAtlas = PartAtlas.new()
	atlas.add({ material: _box(0.1) }, PartAtlas.Role.FINE)
	atlas.add({ material: _box(0.1) }, PartAtlas.Role.FLAT)
	atlas.finish()
	var batches: PartBatches = PartBatches.new()
	for place: Vector3 in [
		Vector3(10, 0, 10), Vector3(12, 0, 14), Vector3(200, 0, 10), Vector3(200, 0, 220)
	] as Array[Vector3]:
		batches.place(0, Transform3D(Basis.IDENTITY, place), Color.WHITE)
	batches.place(1, Transform3D.IDENTITY, Color.WHITE)
	var parent: Node3D = Node3D.new()
	PartSorter.add_nodes(parent, PartSorter.collect(atlas, batches.buffers))
	check_equal(parent.get_child_count(), 4, "Drei Viertel und die flachen Teile in der Ferne")
	var ends: int = 0
	for node: MultiMeshInstance3D in parent.get_children():
		check_equal(node.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Ohne Schatten")
		if node.visibility_range_end == 0.0:
			check_equal(node.layers, RenderLayers.WORLD, "Ferne Teile sieht jede Kamera")
			continue
		ends += 1
		check_equal(node.layers, RenderLayers.DETAIL, "In den Spiegeln fehlen Kleinteile")
		var margin: float = node.visibility_range_end - PartAtlas.NEAR_RANGE
		check(margin > 0.0 and margin < 30.0, "Zuschlag für die Ausdehnung: %.1f m" % margin)
	check_equal(ends, 3, "Nahe Teile mit Sichtgrenze")
	parent.free()


## Die genaue Form gilt bis zu einer Entfernung, ab der die schlichte schon steht.
func test_forms_take_turns_without_a_gap() -> void:
	var material: ShaderMaterial = _material()
	var atlas: PartAtlas = PartAtlas.new(4)
	var part: int = atlas.add({ material: _box() }, PartAtlas.Role.SOLID, { material: _box(0.9) })
	var group: int = atlas.add_far({ material: _box(3.0) })
	var early: int = atlas.add({ material: _box() })
	atlas.end_early(early)
	atlas.finish()
	check(atlas.spans_of(group, PartAtlas.Form.NEAR).is_empty(), "Nur in der Ferne")
	check(atlas.spans_of(early, PartAtlas.Form.FAR).is_empty(), "Nur in der Nähe")
	check(
		atlas.spans_of(part, PartAtlas.Form.NEAR)[0].first != atlas.spans_of(part, PartAtlas.Form.FAR)[0].first,
		"Zwei Formen eines Teils"
	)
	for pair: Array in [
		[atlas.material_for(material, PartAtlas.Form.NEAR), atlas.material_for(material, PartAtlas.Form.FAR)],
		[atlas.shadow_material(PartAtlas.Form.NEAR), atlas.shadow_material(PartAtlas.Form.FAR)],
	] as Array[Array]:
		var near_end: float = (pair[0] as ShaderMaterial).get_shader_parameter(&"part_reach")
		var far_start: float = -((pair[1] as ShaderMaterial).get_shader_parameter(&"part_reach") as float)
		check(far_start > 0.0 and far_start < near_end, "Von %.0f m, bis %.0f m" % [far_start, near_end])
	check_equal(atlas.material_for(material).get_shader_parameter(&"part_reach"), 0.0, "Ganze Teile gelten immer")


## Lampen reichen nicht weit: Der Schatten ganzer Kacheln liegt auf einer eigenen Ebene.
func test_shadows_of_whole_tiles_have_their_own_layer() -> void:
	var material: ShaderMaterial = _material()
	var atlas: PartAtlas = PartAtlas.new()
	atlas.add({ material: _box() })
	atlas.finish()
	var batches: PartBatches = PartBatches.new()
	for place: Vector3 in [Vector3(10, 0, 10), Vector3(90, 0, 10)] as Array[Vector3]:
		batches.place(0, Transform3D(Basis.IDENTITY, place), Color.WHITE)
	var parent: Node3D = Node3D.new()
	PartSorter.add_nodes(parent, PartSorter.collect(atlas, batches.buffers))
	var near: int = 0
	var far: int = 0
	for node: MultiMeshInstance3D in parent.get_children():
		if node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		if node.visibility_range_end > 0.0:
			near += 1
			check_equal(node.layers, RenderLayers.WORLD, "Nahe Schatten gelten auch für Lampen")
			check(node.visibility_range_end < PartAtlas.SHADOW_RANGE + 20.0, "Nur im Umkreis")
		else:
			far += 1
			check_equal(node.layers, RenderLayers.DISTANT_SHADOW, "Ferne Schatten")
	# Die Orte liegen im selben Viertel, aber in verschiedenen Sechzehnteln der Kachel.
	check_equal([near, far], [2, 1], "Schatten je Sechzehntel und für die ganze Kachel")
	parent.free()


## Jedes Teil der Sammlungen, das nicht als Kleinteil verschwindet, hat eine Form für die Ferne.
func test_kits_are_cheap_from_afar() -> void:
	var materials: WorldMaterials = WorldMaterials.new()
	materials.facade.shader = load("res://src/world/buildings/facade.gdshader")
	for plain: ShaderMaterial in [materials.glass, materials.lamp_lens] as Array[ShaderMaterial]:
		plain.shader = _SHADER
	materials.paint = _material()
	materials.plots = PlotMaterials.new()
	materials.plots.wire.shader = load("res://src/world/plots/mesh_fence.gdshader")
	var atlases: Dictionary[String, PartAtlas] = {
		"Gebäude": BuildingKit.new(materials).atlas,
		"Höfe": YardKit.new(materials).atlas,
		"Ausstattung": FixtureKit.new(materials).atlas,
	}
	for label: String in atlases:
		var atlas: PartAtlas = atlases[label]
		var sums: Vector2i = Vector2i.ZERO
		for part: int in atlas.size():
			var counts: Vector2i = Vector2i.ZERO
			for span: PartAtlas.Span in atlas.spans_of(part, PartAtlas.Form.NEAR):
				counts.x += span.count
			for span: PartAtlas.Span in atlas.spans_of(part, PartAtlas.Form.FAR):
				counts.y += span.count
			sums += counts
			check(
				counts.y > 0 or atlas.role_of(part) == PartAtlas.Role.FINE, "%s: Teil %d fehlt in der Ferne" % [label, part]
			)
			check(counts.y <= counts.x, "%s: Teil %d ist in der Ferne aufwendiger" % [label, part])
		check(sums.y < sums.x * 0.6, "%s: %d Splitter nah, %d fern" % [label, sums.x, sums.y])


func test_tile_meshes_separate_shadows_and_details() -> void:
	var material: ShaderMaterial = _material()
	var mesh: TileMesh = TileMesh.new()
	check(mesh.is_empty(), "Anfangs leer")
	mesh.add_raised(_box(), material)
	mesh.add_flat(_box(), material)
	mesh.add_near({ material: _box(10.0) })
	mesh.add_near({ material: SurfaceBuilder.new() })
	var root: Node3D = mesh.instantiate()
	check_equal(root.get_child_count(), 3, "Ohne leere Teilstücke")
	var shadows: Array[int] = []
	for node: MeshInstance3D in root.get_children():
		shadows.append(node.cast_shadow)
	const OFF: int = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	check_equal(shadows, [GeometryInstance3D.SHADOW_CASTING_SETTING_ON, OFF, OFF] as Array[int], "Schatten")
	var detail: MeshInstance3D = root.get_child(2)
	check_equal(detail.layers, RenderLayers.DETAIL, "Feinheiten fehlen in den Spiegeln")
	check_near(
		detail.visibility_range_end, TileMesh.NEAR_RANGE + Vector3(20, 20, 20).length() * 0.5, 0.01, "Sichtgrenze"
	)
	root.free()
