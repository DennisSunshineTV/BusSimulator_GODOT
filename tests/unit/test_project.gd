extends TestCase
## Prüft projektweite Regeln.

const _FORBIDDEN_EXTENSIONS: PackedStringArray = [
	"glb", "gltf", "fbx", "obj", "dae", "blend", "png", "jpg", "jpeg", "webp", "tga", "exr",
	"hdr", "bmp", "wav", "ogg", "mp3", "ttf", "otf", "woff", "woff2", "gdextension"
]


func _collect_files(directory: String) -> PackedStringArray:
	var files: PackedStringArray = []
	for file_name: String in DirAccess.get_files_at(directory):
		files.append(directory.path_join(file_name))
	for child: String in DirAccess.get_directories_at(directory):
		if not child.begins_with("."):
			files.append_array(_collect_files(directory.path_join(child)))
	return files


## Fremde Modelle, Texturen, Klänge, Schriften und Plugins sind ausgeschlossen.
func test_no_external_assets() -> void:
	for path: String in _collect_files("res://"):
		check(path.get_extension().to_lower() not in _FORBIDDEN_EXTENSIONS, "Fremddatei: " + path)
	check(not DirAccess.dir_exists_absolute("res://addons"), "Kein Plugin-Ordner")


func test_all_scripts_compile() -> void:
	for path: String in _collect_files("res://src") + _collect_files("res://tools"):
		if path.ends_with(".gd"):
			var script: GDScript = load(path) as GDScript
			check(script != null and script.can_instantiate(), "Kompiliert nicht: " + path)


func test_all_scenes_load() -> void:
	for path: String in _collect_files("res://src"):
		if path.ends_with(".tscn"):
			var scene: PackedScene = load(path) as PackedScene
			check(scene != null and scene.can_instantiate(), "Lädt nicht: " + path)


## Fehler landen beim [ErrorCollector]. Was erst die Grafikkarte bemängelt, prüft test_shaders.gd.
func test_all_shaders_parse() -> void:
	var count: int = 0
	for path: String in _collect_files("res://src"):
		if path.ends_with(".gdshader"):
			var shader: Shader = load(path) as Shader
			# Erst die Frage nach den Uniforms lässt Godot ohne Bildausgabe den Quelltext lesen.
			var is_silent: bool = shader.get_shader_uniform_list().is_empty()
			check(not is_silent or not shader.code.contains("\nuniform "), "Fehlerhaft: " + path)
			count += 1
	check(count > 40, "Shader gefunden (%d)" % count)


## Compute-Shader übersetzt schon der Import; seine Fehler stehen in der Ressource.
func test_all_compute_shaders_compile() -> void:
	var count: int = 0
	for path: String in _collect_files("res://src"):
		if path.ends_with(".glsl"):
			var file: RDShaderFile = load(path) as RDShaderFile
			check(file != null, "Lädt nicht: " + path)
			if file == null:
				continue
			var problem: String = file.base_error
			if problem.is_empty():
				problem = file.get_spirv().compile_error_compute
			check(problem.is_empty(), "Shader %s: %s" % [path.get_file(), problem.strip_edges()])
			count += 1
	check(count > 20, "Oberflächen-Shader gefunden (%d)" % count)


## Godot importiert Compute-Shader nicht neu, wenn sich nur eine eingebundene Datei ändert.
func test_imported_compute_shaders_are_current() -> void:
	const IMPORTED: String = "res://.godot/imported/"
	var newest: int = 0
	for path: String in _collect_files("res://src"):
		if path.ends_with(".glslinc"):
			newest = maxi(newest, FileAccess.get_modified_time(path))
	check(newest > 0, "Eingebundene Dateien gefunden")
	for file_name: String in DirAccess.get_files_at(IMPORTED):
		if ".glsl-" in file_name and file_name.ends_with(".res"):
			check(
				FileAccess.get_modified_time(IMPORTED + file_name) >= newest,
				"%s ist veraltet: .godot/imported/*.glsl-* löschen und neu importieren" % file_name
			)


## Verworfene Texturfelder bringen Godot 4.8 zum Absturz, siehe
## [method MaterialLibrary.create_texture_array]. Drei Felder anzulegen und nur eines zu behalten,
## fällt im Quelltext kaum auf und stürzt nur bei jedem zwölften Ladevorgang ab.
func test_no_texture_array_is_thrown_away() -> void:
	var picked: RegEx = RegEx.create_from_string("create_texture_arrays\\([^\\n]*\\)\\s*\\[")
	check(picked.search("library.create_texture_arrays(bare)[0]") != null, "Suchmuster greift")
	for path: String in _collect_files("res://src"):
		if path.ends_with(".gd"):
			var found: RegExMatch = picked.search(FileAccess.get_file_as_string(path))
			check(found == null, "%s legt Texturfelder an, die niemand braucht" % path)


func test_strict_typing_is_enforced() -> void:
	const ERROR_LEVEL: int = 2
	for warning: String in [
		"untyped_declaration", "unsafe_property_access", "unsafe_method_access"
	] as Array[String]:
		var level: int = ProjectSettings.get_setting("debug/gdscript/warnings/" + warning)
		check_equal(level, ERROR_LEVEL, warning)


func test_physics_configuration() -> void:
	check_equal(ProjectSettings.get_setting("physics/3d/physics_engine"), "Jolt Physics", "Engine")
	check_equal(Engine.physics_ticks_per_second, 120, "Physiktakt")
	check(get_tree().physics_interpolation, "Interpolation aktiv")
