class_name GrassField
extends Node3D
## Bodendecke um die aktive Kamera: ein dichter Ring aus Büscheln und ein lockerer dahinter, für
## die Spiegel stattdessen eine lichte Wiese aus größeren Büscheln. Die Gitter rücken rasterweise
## mit, die Büschel selbst bleiben dadurch ortsfest.


## Büschel in gleichmäßigem Gitter. Es besteht aus Feldern, damit nur die sichtbaren gezeichnet
## werden.
class Ring:
	extends Node3D
	## Felder je Achse; bei ungerader Zahl steht die Kamera mitten in einem.
	const _PATCHES: int = 3
	## So weit ragen Büschel über ihren Gitterpunkt hinaus.
	const _MARGIN: float = 2.0

	var _spacing: float = 0.4
	var _material: ShaderMaterial = ShaderMaterial.new()
	var _patches: Array[MultiMeshInstance3D] = []

	func _init(p_name: String, maps: Dictionary[StringName, Variant], layer: int) -> void:
		name = p_name
		_material.shader = _SHADER
		for key: StringName in maps:
			_material.set_shader_parameter(key, maps[key])
		for _patch: int in _PATCHES * _PATCHES:
			var patch: MultiMeshInstance3D = MultiMeshInstance3D.new()
			patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			patch.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			patch.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			patch.layers = layer
			patch.material_override = _material
			_patches.append(patch)
			add_child(patch)

	## Verteilt Büschel zwischen [param inner] und [param reach] Metern; an beiden Rändern blendet
	## der Shader über. [param growth] macht sie größer, wenn sie weit auseinander stehen.
	func spread(mesh: Mesh, spacing: float, inner: float, reach: float, growth: float) -> void:
		_spacing = spacing
		_material.set_shader_parameter(&"spacing", spacing)
		_material.set_shader_parameter(&"inner", inner)
		_material.set_shader_parameter(&"reach", reach)
		_material.set_shader_parameter(&"growth", growth)
		var steps: int = int(reach / spacing)
		var wide: float = (steps * 2 + 1) / float(_PATCHES)
		# Näher blendet der Shader alles aus, auch wenn die Kamera neben dem Gitterpunkt steht.
		var hole: float = inner * 0.7 - 1.0 - spacing
		for index: int in _patches.size():
			var corner: Vector2i = Vector2i(index % _PATCHES, floori(index / float(_PATCHES)))
			var first: Vector2i = Vector2i((Vector2(corner) * wide).round())
			var last: Vector2i = Vector2i((Vector2(corner + Vector2i.ONE) * wide).round())
			var buffer: PackedFloat32Array = []
			for column: int in range(first.x - steps, last.x - steps):
				for row: int in range(first.y - steps, last.y - steps):
					var place: Vector2 = Vector2(column, row) * spacing
					if place.length() < reach and place.length() > hole:
						buffer.append_array([
							1.0, 0.0, 0.0, place.x, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, place.y
						])
			var instances: MultiMesh = MultiMesh.new()
			instances.transform_format = MultiMesh.TRANSFORM_3D
			instances.mesh = mesh
			instances.instance_count = floori(buffer.size() / 12.0)
			instances.buffer = buffer
			var from: Vector2 = Vector2(first - Vector2i.ONE * steps) * spacing
			var size: Vector2 = Vector2(last - first) * spacing
			instances.custom_aabb = AABB(
				Vector3(from.x, -60.0, from.y), Vector3(size.x, 120.0, size.y)
			).grow(_MARGIN)
			_patches[index].multimesh = instances

	func follow(eye: Vector3) -> void:
		var place: Vector3 = Vector3(
			snappedf(eye.x, _spacing), snappedf(eye.y, 1.0), snappedf(eye.z, _spacing)
		)
		if place != position:
			position = place


const _SHADER: Shader = preload("res://src/world/vegetation/grass.gdshader")
## Anteil des dichten Rings an der Reichweite.
const _NEAR_SHARE: float = 0.3
## Abstand der Büschel im Verhältnis zum dichten Ring und ihre Größe.
const _FAR_SPACING: float = 1.5
const _FAR_GROWTH: float = 1.2
const _MIRROR_SPACING: float = 3.0
const _MIRROR_GROWTH: float = 1.7

var _near: Ring
var _far: Ring
var _mirrored: Ring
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
	_near = Ring.new("Nah", shared, RenderLayers.DETAIL)
	_far = Ring.new("Fern", shared, RenderLayers.DETAIL)
	_mirrored = Ring.new("Spiegel", shared, RenderLayers.MIRROR)
	for ring: Ring in [_near, _far, _mirrored] as Array[Ring]:
		add_child(ring)


func _ready() -> void:
	Graphics.profile_changed.connect(_apply_profile)
	_apply_profile(Graphics.profile)


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		for ring: Ring in [_near, _far, _mirrored] as Array[Ring]:
			ring.follow(camera.global_position)


func _apply_profile(profile: GraphicsProfile) -> void:
	visible = profile.grass_distance > 0.0
	_terrain.set_shader_parameter(&"plant_reach", maxf(profile.grass_distance, 1.0))
	if not visible:
		return
	var reach: float = profile.grass_distance
	var border: float = reach * _NEAR_SHARE
	var spacing: float = profile.grass_spacing
	_near.spread(_create_tuft(5, 2), spacing, 0.0, border, 1.0)
	_far.spread(_create_tuft(3, 1), spacing * _FAR_SPACING, border, reach, _FAR_GROWTH)
	_mirrored.visible = profile.mirror_height > 0
	if _mirrored.visible:
		_mirrored.spread(_create_tuft(4, 1), spacing * _MIRROR_SPACING, 0.0, reach, _MIRROR_GROWTH)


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
