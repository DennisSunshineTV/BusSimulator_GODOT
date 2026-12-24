class_name GrassField
extends Node3D
## Bodendecke um die aktive Kamera: ein dichter Ring aus Büscheln und ein lockerer dahinter.
## Die Gitter rücken rasterweise mit, die Büschel selbst bleiben dadurch ortsfest.


## Büschel in gleichmäßigem Gitter.
class Ring:
	extends MultiMeshInstance3D
	var spacing: float = 0.4

	func _init(p_name: String, noise_and_maps: Dictionary[StringName, Variant]) -> void:
		name = p_name
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var material: ShaderMaterial = ShaderMaterial.new()
		material.shader = _SHADER
		for key: StringName in noise_and_maps:
			material.set_shader_parameter(key, noise_and_maps[key])
		material_override = material

	## Verteilt Büschel zwischen [param inner] und [param reach] Metern.
	func spread(mesh: Mesh, p_spacing: float, inner: float, reach: float) -> void:
		spacing = p_spacing
		var material: ShaderMaterial = material_override
		material.set_shader_parameter(&"spacing", spacing)
		material.set_shader_parameter(&"inner", inner)
		material.set_shader_parameter(&"reach", reach)
		var buffer: PackedFloat32Array = []
		var steps: int = int(reach / spacing)
		var count: int = 0
		for column: int in range(-steps, steps + 1):
			for row: int in range(-steps, steps + 1):
				var place: Vector2 = Vector2(column, row) * spacing
				if place.length() < reach and place.length() > inner * _BLEND - spacing:
					count += 1
					buffer.append_array([
						1.0, 0.0, 0.0, place.x, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, place.y
					])
		var instances: MultiMesh = MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = mesh
		instances.instance_count = count
		instances.buffer = buffer
		instances.custom_aabb = AABB(
			Vector3(-reach, -60.0, -reach), Vector3(reach, 60.0, reach) * 2.0
		)
		multimesh = instances

	func follow(eye: Vector3) -> void:
		position = Vector3(
			snappedf(eye.x, spacing), snappedf(eye.y, 1.0), snappedf(eye.z, spacing)
		)


const _SHADER: Shader = preload("res://src/world/vegetation/grass.gdshader")
## Anteil des dichten Rings an der Reichweite.
const _NEAR_SHARE: float = 0.3
const _FAR_SPACING: float = 1.5
## Ab diesem Anteil seiner Reichweite geht der nahe Ring in den fernen über.
const _BLEND: float = 0.7

var _near: Ring
var _far: Ring
var _terrain: ShaderMaterial


func _init(world: WorldData, materials: WorldMaterials, detail: GroundDetailLayer) -> void:
	name = "Gras"
	var library: MaterialLibrary = MaterialLibrary.shared()
	var plant_colors: PackedVector3Array = []
	for id: StringName in SurfaceRecipes.HERBS:
		plant_colors.append(_light_of(library.average_of(id)))
	var shared: Dictionary[StringName, Variant] = {
		&"height_map": _create_height_map(world),
		&"ground_map": materials.ground_map,
		&"field_map": materials.field_map,
		&"crop_table": materials.crops.texture,
		&"detail_map": detail.texture,
		&"lift_map": detail.texture,
		&"macro_noise": MacroNoise.shared(),
		&"height_base": world.height_base,
		&"map_origin": world.grid_origin,
		&"map_step": world.grid_step,
		&"plants": WorldMaterials.herb_arrays[0],
		&"plant_details": WorldMaterials.herb_arrays[2],
		&"plant_colors": plant_colors,
		&"ground_colors": materials.ground_colors(),
		&"plant_sizes": HerbPlan.SIZES,
		&"plant_crops": HerbPlan.CROPS,
	}
	_terrain = materials.terrain
	_near = Ring.new("Nah", shared)
	_far = Ring.new("Fern", shared)
	add_child(_near)
	add_child(_far)


func _ready() -> void:
	Graphics.profile_changed.connect(_apply_profile)
	_apply_profile(Graphics.profile)


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		_near.follow(camera.global_position)
		_far.follow(camera.global_position)


func _apply_profile(profile: GraphicsProfile) -> void:
	visible = profile.grass_distance > 0.0
	_terrain.set_shader_parameter(&"plant_reach", maxf(profile.grass_distance, 1.0))
	if not visible:
		return
	var border: float = profile.grass_distance * _NEAR_SHARE
	_near.spread(_create_tuft(5, 2), profile.grass_spacing, 0.0, border)
	_far.spread(
		_create_tuft(3, 1), profile.grass_spacing * _FAR_SPACING, border, profile.grass_distance
	)


static func _light_of(color: Color) -> Vector3:
	return Vector3(color.r, color.g, color.b)


## Rohdaten der Höhen; je zwei Byte ergeben Zentimeter über [member WorldData.height_base].
static func _create_height_map(world: WorldData) -> ImageTexture:
	return ImageTexture.create_from_image(Image.create_from_data(
		world.grid_size.x, world.grid_size.y, false, Image.FORMAT_RG8, world.heights
	))


## Rosette aus [param cards] Karten mit [param segments] Abschnitten in Einheitsgröße.
## VERTEX: Lage auf der Karte, NORMAL: nach außen, COLOR: r = Höhe, g = Zufall, b = Fußabstand.
static func _create_tuft(cards: int, segments: int) -> ArrayMesh:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 5
	var builder: SurfaceBuilder = SurfaceBuilder.new()
	for card: int in cards:
		var angle: float = TAU * (card + random.randf_range(-0.25, 0.25)) / cards
		var outward: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var side: Vector3 = outward.rotated(Vector3.UP, PI * 0.5 + random.randf_range(-0.5, 0.5))
		var pick: float = random.randf()
		var foot: float = random.randf_range(0.25, 1.0)
		var is_mirrored: bool = random.randf() < 0.5
		var first: int = builder.vertices.size()
		for level: int in segments + 1:
			var height: float = level / float(segments)
			for edge: float in [-0.5, 0.5] as Array[float]:
				var u: float = 0.5 - edge if is_mirrored else 0.5 + edge
				builder.add_vertex(
					side * edge + Vector3.UP * height, outward, Vector2(u, 1.0 - height),
					Color(height, pick, foot)
				)
		for level: int in segments:
			var corner: int = first + level * 2
			builder.add_triangle(corner, corner + 2, corner + 3)
			builder.add_triangle(corner, corner + 3, corner + 1)
	var mesh: ArrayMesh = ArrayMesh.new()
	builder.append_to(mesh, null)
	return mesh
