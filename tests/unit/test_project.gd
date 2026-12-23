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
	for path: String in _collect_files("res://src"):
		if path.ends_with(".gd"):
			var script: GDScript = load(path) as GDScript
			check(script != null and script.can_instantiate(), "Kompiliert nicht: " + path)


func test_all_scenes_load() -> void:
	for path: String in _collect_files("res://src"):
		if path.ends_with(".tscn"):
			var scene: PackedScene = load(path) as PackedScene
			check(scene != null and scene.can_instantiate(), "Lädt nicht: " + path)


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
