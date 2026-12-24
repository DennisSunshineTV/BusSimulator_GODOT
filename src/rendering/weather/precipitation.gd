class_name Precipitation
extends MultiMeshInstance3D
## Regen und Schnee in einem Würfel um die aktive Kamera.
##
## Jeder Tropfen fällt endlos durch den Würfel und bleibt dabei ortsfest zur Welt; der
## Shader rechnet Lage, Bewegungsunschärfe und Abschattung durch Dächer.

const _SHADER: Shader = preload("res://src/rendering/weather/precipitation.gdshader")
const _MAX_SHELTERS: int = 4
const _REACH: float = 10.0
const _CEILING_REACH: float = 25.0


class Shelter:
	extends RefCounted
	var node: Node3D
	var box: AABB


var _material: ShaderMaterial = ShaderMaterial.new()
var _shelters: Array[Shelter] = []
var _last_eye: Vector3 = Vector3.INF
var _eye_velocity: Vector3 = Vector3.ZERO
var _covered: float = 0.0


func _init() -> void:
	name = "Niederschlag"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 100
	visible = false
	top_level = true
	_material.shader = _SHADER
	# Vor Nebelscheiben, aber hinter den Busscheiben zeichnen.
	_material.render_priority = -1


func add_shelter(node: Node3D, box: AABB) -> void:
	var shelter: Shelter = Shelter.new()
	shelter.node = node
	shelter.box = box
	_shelters.append(shelter)


func configure(count: int) -> void:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = _material
	var instances: MultiMesh = MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.mesh = quad
	instances.instance_count = count
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 77
	var buffer: PackedFloat32Array = []
	buffer.resize(count * 16)
	for index: int in count:
		buffer[index * 16] = 1.0
		buffer[index * 16 + 5] = 1.0
		buffer[index * 16 + 10] = 1.0
		for number: int in 4:
			buffer[index * 16 + 12 + number] = random.randf()
	instances.buffer = buffer
	instances.custom_aabb = AABB(Vector3.ONE * -_REACH, Vector3.ONE * _REACH * 2.0)
	multimesh = instances
	_material.set_shader_parameter(&"reach", _REACH)


## Beleuchtung durch Himmel und Sonne oder Mond.
func set_light(sky: Vector3, sun: Vector3, direction: Vector3) -> void:
	_material.set_shader_parameter(&"sky_light", sky)
	_material.set_shader_parameter(&"sun_light", sun)
	_material.set_shader_parameter(&"sun_direction", direction)


func _process(delta: float) -> void:
	var weather: Weather = Atmosphere.weather
	var strength: float = maxf(weather.rain, weather.snowfall)
	visible = strength > 0.01
	var camera: Camera3D = get_viewport().get_camera_3d()
	if not visible or camera == null:
		_last_eye = Vector3.INF
		return
	var eye: Vector3 = camera.get_global_transform_interpolated().origin
	if _last_eye.is_finite() and delta > 0.0:
		var velocity: Vector3 = (eye - _last_eye) / delta
		# Sprünge der Kamera sind keine Fahrt.
		if velocity.length() < 60.0:
			_eye_velocity = _eye_velocity.lerp(velocity, 1.0 - exp(-12.0 * delta))
		else:
			_eye_velocity = Vector3.ZERO
	_last_eye = eye
	global_position = eye
	_material.set_shader_parameter(&"eye_velocity", _eye_velocity)
	_material.set_shader_parameter(&"snow_share", weather.snowfall / (weather.snowfall + weather.rain))
	_material.set_shader_parameter(&"strength", strength * (1.0 - _covered))
	_update_shelters()


func _physics_process(_delta: float) -> void:
	if not visible or not _last_eye.is_finite():
		return
	# Unter Brücken und Vordächern fällt nichts.
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		_last_eye + Vector3.UP * 3.0, _last_eye + Vector3.UP * _CEILING_REACH
	)
	var is_covered: bool = not get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	_covered = move_toward(_covered, 1.0 if is_covered else 0.0, 0.05)


func _update_shelters() -> void:
	var frames: Array[Projection] = []
	var count: int = 0
	_shelters.assign(_shelters.filter(
		func(shelter: Shelter) -> bool: return is_instance_valid(shelter.node)
	))
	for shelter: Shelter in _shelters:
		if count == _MAX_SHELTERS or not shelter.node.is_visible_in_tree():
			continue
		# Weltpunkt → Einheitswürfel um den geschützten Raum.
		var unit: Transform3D = Transform3D(
			Basis.from_scale(shelter.box.size * 0.5), shelter.box.get_center()
		)
		frames.append(Projection(
			(shelter.node.get_global_transform_interpolated() * unit).affine_inverse()
		))
		count += 1
	while frames.size() < _MAX_SHELTERS:
		frames.append(Projection.IDENTITY)
	_material.set_shader_parameter(&"shelters", frames)
	_material.set_shader_parameter(&"shelter_count", count)
