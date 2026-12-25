extends TestCase
## Übersetzt jeden Shader des Projekts auf der Grafikkarte. Ohne Bildausgabe prüft Godot
## nur die Syntax, manche Fehler zeigen sich erst hier.


func _collect(directory: String) -> PackedStringArray:
	var files: PackedStringArray = []
	for file_name: String in DirAccess.get_files_at(directory):
		if file_name.ends_with(".gdshader"):
			files.append(directory.path_join(file_name))
	for child: String in DirAccess.get_directories_at(directory):
		files.append_array(_collect(directory.path_join(child)))
	return files


func test_all_shaders_compile_on_the_device() -> void:
	var paths: PackedStringArray = _collect("res://src")
	check(paths.size() > 10, "Shader gefunden (%d)" % paths.size())
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(64, 64)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.own_world_3d = true
	add_child(viewport)
	var camera: Camera3D = Camera3D.new()
	camera.position = Vector3(0.0, 0.0, 4.0)
	viewport.add_child(camera)
	var part_shaders: int = 0
	var merged_shaders: int = 0
	for path: String in paths:
		var shader: Shader = load(path) as Shader
		check(shader != null and not shader.code.is_empty(), "Lädt nicht: " + path)
		if shader == null or shader.get_mode() != Shader.MODE_SPATIAL:
			continue
		_show(viewport, shader)
		if PartAtlas.is_part_shader(shader):
			_show(viewport, PartAtlas.variant_of(shader))
			part_shaders += 1
		if MergedLayer.is_merged_shader(shader):
			_show(viewport, ShaderVariant.of(shader, ShaderVariant.MERGED))
			merged_shaders += 1
	check(part_shaders >= 8, "Fassungen für Bauteile: %d" % part_shaders)
	check(merged_shaders >= 2, "Fassungen für zusammengefasste Kacheln: %d" % merged_shaders)
	# Fehler landen beim ErrorCollector und lassen den Test scheitern.
	for frame: int in 4:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	check(viewport.get_texture().get_image() != null, "Bild gerendert")


static func _show(viewport: SubViewport, shader: Shader) -> void:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = SphereMesh.new()
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	node.material_override = material
	viewport.add_child(node)
