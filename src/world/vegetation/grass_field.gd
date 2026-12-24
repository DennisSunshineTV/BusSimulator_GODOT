class_name GrassField
extends MultiMeshInstance3D
## Grasnarbe um die aktive Kamera. Das Instanzgitter rückt rasterweise mit, die
## Halme selbst bleiben dadurch ortsfest.

const _SHADER: Shader = preload("res://src/world/vegetation/grass.gdshader")
const _BLADES: int = 6
const _CLUMP_RADIUS: float = 0.2

var _material: ShaderMaterial = ShaderMaterial.new()
var _spacing: float = 0.3


func _init(world: WorldData, ground_map: Texture2D, noise: Texture2D) -> void:
	name = "Gras"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_material.shader = _SHADER
	_material.set_shader_parameter(&"height_map", _create_height_map(world))
	_material.set_shader_parameter(&"ground_map", ground_map)
	_material.set_shader_parameter(&"macro_noise", noise)
	_material.set_shader_parameter(&"map_origin", world.grid_origin)
	_material.set_shader_parameter(&"map_step", world.grid_step)


func _ready() -> void:
	Graphics.profile_changed.connect(_apply_profile)
	_apply_profile(Graphics.profile)


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye: Vector3 = camera.global_position
	position = Vector3(
		snappedf(eye.x, _spacing), snappedf(eye.y, 1.0), snappedf(eye.z, _spacing)
	)


func _apply_profile(profile: GraphicsProfile) -> void:
	visible = profile.grass_distance > 0.0
	if not visible:
		return
	_spacing = profile.grass_spacing
	var reach: float = profile.grass_distance
	_material.set_shader_parameter(&"spacing", _spacing)
	_material.set_shader_parameter(&"reach", reach)
	var places: PackedVector2Array = []
	var steps: int = int(reach / _spacing)
	for column: int in range(-steps, steps + 1):
		for row: int in range(-steps, steps + 1):
			var place: Vector2 = Vector2(column, row) * _spacing
			if place.length() < reach:
				places.append(place)
	var instances: MultiMesh = MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = _create_clump()
	instances.instance_count = places.size()
	var buffer: PackedFloat32Array = []
	for place: Vector2 in places:
		buffer.append_array([
			1.0, 0.0, 0.0, place.x, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, place.y
		])
	instances.buffer = buffer
	instances.custom_aabb = AABB(Vector3(-reach, -60.0, -reach), Vector3(reach, 60.0, reach) * 2.0)
	multimesh = instances


static func _create_height_map(world: WorldData) -> ImageTexture:
	var values: PackedFloat32Array = []
	values.resize(world.grid_size.x * world.grid_size.y)
	for cell: int in values.size():
		values[cell] = world.height_base + world.heights.decode_u16(cell * 2) * 0.01
	return ImageTexture.create_from_image(Image.create_from_data(
		world.grid_size.x, world.grid_size.y, false, Image.FORMAT_RF, values.to_byte_array()
	))


## Büschel mit Einheitshöhe; COLOR.r wächst zur Halmspitze.
func _create_clump() -> ArrayMesh:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 5
	var builder: SurfaceBuilder = SurfaceBuilder.new()
	for blade: int in _BLADES:
		var angle: float = blade * 2.39996
		var root: Vector3 = Vector3(cos(angle), 0.0, sin(angle)) * _CLUMP_RADIUS * sqrt(
			(blade + 0.5) / _BLADES
		)
		var facing: float = random.randf_range(0.0, TAU)
		var side: Vector3 = Vector3(cos(facing), 0.0, sin(facing)) * 0.009
		var lean: Vector3 = Vector3(-sin(facing), 0.0, cos(facing)) * random.randf_range(0.03, 0.13)
		var height: float = random.randf_range(0.65, 1.0)
		var middle: Vector3 = root + lean * 0.35 + Vector3.UP * height * 0.55
		var first: int = builder.add_vertex(root - side, Vector3.UP, Vector2.ZERO, Color(0, 0, 0))
		builder.add_vertex(root + side, Vector3.UP, Vector2.ZERO, Color(0, 0, 0))
		builder.add_vertex(middle - side * 0.7, Vector3.UP, Vector2.ZERO, Color(0.5, 0, 0))
		builder.add_vertex(middle + side * 0.7, Vector3.UP, Vector2.ZERO, Color(0.5, 0, 0))
		builder.add_vertex(root + lean + Vector3.UP * height, Vector3.UP, Vector2.ZERO, Color(1, 0, 0))
		builder.add_triangle(first, first + 2, first + 1)
		builder.add_triangle(first + 1, first + 2, first + 3)
		builder.add_triangle(first + 2, first + 4, first + 3)
	var mesh: ArrayMesh = ArrayMesh.new()
	builder.append_to(mesh, _material)
	return mesh
