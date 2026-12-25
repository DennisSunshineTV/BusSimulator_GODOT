class_name CloudShadows
extends SubViewport
## Zeichnet eine Karte des Lichts, das die Wolken durchlassen, und stellt sie allen Oberflächen
## bereit. Die Wolken ziehen nur; neu gezeichnet wird, wenn Sonnenstand oder Bewölkung sich ändern.

const _SHADER: Shader = preload("res://src/rendering/sky/cloud_shadow.gdshader")
const _SIZE: int = 512
## Änderungen, ab denen neu gezeichnet wird.
const _TURN: float = 0.0025
const _CHANGE: float = 0.004

var _material: ShaderMaterial = ShaderMaterial.new()
var _direction: Vector3 = Vector3.ZERO
var _cover: float = -1.0
var _depth: float = -1.0


func _init() -> void:
	name = "Wolkenschatten"
	size = Vector2i(_SIZE, _SIZE)
	disable_3d = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	_material.shader = _SHADER
	_material.set_shader_parameter(&"cloud_shape", CloudField.shared().shape)
	_material.set_shader_parameter(&"span", CloudField.SPAN)
	var sheet: ColorRect = ColorRect.new()
	sheet.size = Vector2(_SIZE, _SIZE)
	sheet.material = _material
	add_child(sheet)


func _enter_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"cloud_shadow", get_texture())


## [param gap] ist der Durchlass am Ort [param eye], [param strength] die Sonne im Verhältnis zum
## Himmelslicht.
func update(direction: Vector3, weather: Weather, drift: Vector2, eye: Vector3, gap: float, strength: float) -> void:
	var is_stale: bool = (
		direction.distance_to(_direction) > _TURN or absf(weather.cloud_cover - _cover) > _CHANGE
		or absf(weather.cloud_depth - _depth) > _CHANGE
	)
	if is_stale and direction.y > 0.0:
		_direction = direction
		_cover = weather.cloud_cover
		_depth = weather.cloud_depth
		_material.set_shader_parameter(&"direction", direction)
		_material.set_shader_parameter(&"cover", _cover)
		_material.set_shader_parameter(&"thickness", CloudField.thickness(_depth))
		_material.set_shader_parameter(&"extinction", CloudField.extinction(_depth))
		render_target_update_mode = SubViewport.UPDATE_ONCE
	var slope: float = maxf(_direction.y, 0.05)
	var offset: Vector3 = _direction * (CloudField.BASE_HEIGHT + eye.y) / slope
	var shifted: Vector2 = drift - CloudField.bend(_direction, CloudField.BASE_HEIGHT / slope)
	RenderingServer.global_shader_parameter_set(
		&"cloud_frame", Vector4(offset.x - shifted.x, offset.z - shifted.y, gap, strength)
	)
	RenderingServer.global_shader_parameter_set(
		&"cloud_sun", Vector4(_direction.x, _direction.y, _direction.z, 1.0 / CloudField.SPAN)
	)
