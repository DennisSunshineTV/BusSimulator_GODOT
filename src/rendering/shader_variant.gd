class_name ShaderVariant
extends RefCounted
## Fassungen eines Shaders, in denen eine Weiche ([code]#define[/code]) gesetzt ist.

## Eckpunkte stammen aus der Textur eines [PartAtlas].
const PARTS: StringName = &"FROM_PARTS"
## Mesh aus mehreren Kacheln, siehe [MergedLayer].
const MERGED: StringName = &"FROM_MERGED"
const _HEAD: String = "shader_type spatial;"
const _INCLUDE: String = "#include \""

static var _shaders: Dictionary[String, Shader] = {}
static var _mutex: Mutex = Mutex.new()


## Liefert für denselben Shader und dieselbe Weiche stets dasselbe Objekt.
static func of(shader: Shader, switch: StringName) -> Shader:
	var key: String = "%d %s" % [shader.get_instance_id(), switch]
	_mutex.lock()
	if not _shaders.has(key):
		_shaders[key] = _create(shader, switch)
	_mutex.unlock()
	return _shaders[key]


static func _create(shader: Shader, switch: StringName) -> Shader:
	# Die Fassung hat keinen Dateipfad und fände Dateien neben dem Original sonst nicht.
	var folder: String = shader.resource_path.get_base_dir() + "/"
	var code: String = shader.code.replace(_INCLUDE, _INCLUDE + folder)
	code = code.replace(folder + "res://", "res://")
	var variant: Shader = Shader.new()
	variant.code = code.replace(_HEAD, "%s\n#define %s" % [_HEAD, switch])
	return variant
