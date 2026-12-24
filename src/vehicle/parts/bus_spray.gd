class_name BusSpray
extends GPUParticles3D
## Gischt hinter einer Achse: Auf nasser Straße Wasserstaub, auf verschneiter Schneestaub.

const _FULL_SPEED: float = 16.0

static var _texture: GradientTexture2D

var _material: StandardMaterial3D = StandardMaterial3D.new()


func setup(at: Vector3) -> void:
	position = at
	amount = 130
	lifetime = 1.1
	local_coords = false
	emitting = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	visibility_aabb = AABB(Vector3(-4.0, -1.0, -3.0), Vector3(8.0, 5.0, 30.0))
	var motion: ParticleProcessMaterial = ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = Vector3(1.15, 0.05, 0.2)
	motion.direction = Vector3(0.0, 0.8, 1.0)
	motion.spread = 22.0
	motion.initial_velocity_min = 1.0
	motion.initial_velocity_max = 3.4
	motion.inherit_velocity_ratio = 0.45
	motion.gravity = Vector3(0.0, -2.2, 0.0)
	motion.damping_min = 1.5
	motion.damping_max = 3.5
	motion.scale_min = 0.6
	motion.scale_max = 1.5
	var growth: Curve = Curve.new()
	growth.add_point(Vector2(0.0, 0.25))
	growth.add_point(Vector2(1.0, 1.0))
	var sizes: CurveTexture = CurveTexture.new()
	sizes.curve = growth
	motion.scale_curve = sizes
	var fade: Gradient = Gradient.new()
	fade.offsets = [0.0, 0.12, 1.0]
	fade.colors = [Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)]
	var ramp: GradientTexture1D = GradientTexture1D.new()
	ramp.gradient = fade
	motion.color_ramp = ramp
	process_material = motion
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_material.vertex_color_use_as_albedo = true
	_material.albedo_texture = _shared_texture()
	_material.roughness = 1.0
	_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_material.proximity_fade_enabled = true
	_material.proximity_fade_distance = 0.4
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE * 1.3
	quad.material = _material
	draw_pass_1 = quad


static func _shared_texture() -> GradientTexture2D:
	if _texture == null:
		var gradient: Gradient = Gradient.new()
		gradient.offsets = [0.0, 0.45, 1.0]
		gradient.colors = [Color(1, 1, 1, 1), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0)]
		_texture = GradientTexture2D.new()
		_texture.gradient = gradient
		_texture.fill = GradientTexture2D.FILL_RADIAL
		_texture.fill_from = Vector2(0.5, 0.5)
		_texture.fill_to = Vector2(1.0, 0.5)
		_texture.width = 64
		_texture.height = 64
	return _texture


func update(speed: float, ground: GroundCondition) -> void:
	var loose: float = maxf(smoothstep(0.25, 0.9, ground.wetness), smoothstep(0.05, 0.4, ground.road_snow))
	var strength: float = loose * smoothstep(4.0, _FULL_SPEED, absf(speed))
	emitting = strength > 0.02
	if not emitting:
		return
	amount_ratio = lerpf(0.25, 1.0, strength)
	var snowy: float = smoothstep(0.05, 0.4, ground.road_snow)
	var shade: Color = Color(0.72, 0.75, 0.78).lerp(Color(0.9, 0.93, 0.97), snowy)
	_material.albedo_color = Color(shade, lerpf(0.08, 0.24, strength))
