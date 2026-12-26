class_name InteriorMaterials
extends RefCounted
## Materialien eines begehbaren Raums; Lampen und Schatten sind je Raum verschieden.

const _SURFACE_SHADER: Shader = preload("res://src/world/interiors/interior_surface.gdshader")
const _GOODS_SHADER: Shader = preload("res://src/world/interiors/goods.gdshader")
const MOST_PEOPLE: int = 16

var surface: ShaderMaterial = ShaderMaterial.new()
var goods: ShaderMaterial = ShaderMaterial.new()
var glass: StandardMaterial3D = StandardMaterial3D.new()


static func create(plan: InteriorPlan, style: RoomStyle, shade: FloorShade) -> InteriorMaterials:
	var result: InteriorMaterials = InteriorMaterials.new()
	result.surface.shader = _SURFACE_SHADER
	result.goods.shader = _GOODS_SHADER
	result.surface.set_shader_parameter(&"noise_map", MacroNoise.shared())
	result.goods.set_shader_parameter(&"to_room", plan.frame.affine_inverse())
	var texture: ImageTexture = ImageTexture.create_from_image(shade.image)
	var around: PackedVector3Array = []
	around.resize(MOST_PEOPLE)
	for material: ShaderMaterial in [result.surface, result.goods] as Array[ShaderMaterial]:
		material.set_shader_parameter(&"lamp_grid", Vector4(0.0, 0.0, style.lamp_pitch.x, style.lamp_pitch.y))
		material.set_shader_parameter(
			&"lamp_panel", Vector4(style.lamp_half.x, style.lamp_half.y, plan.height, style.warmth)
		)
		material.set_shader_parameter(&"floor_shade", texture)
		material.set_shader_parameter(&"shade_area", shade.area)
		material.set_shader_parameter(&"people", around)
	result.glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	result.glass.albedo_color = Color(0.5, 0.6, 0.6, 0.09)
	result.glass.roughness = 0.04
	result.glass.metallic_specular = 0.55
	result.glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	return result


func set_level(level: float) -> void:
	for material: ShaderMaterial in [surface, goods] as Array[ShaderMaterial]:
		material.set_shader_parameter(&"lamp_level", level)


func set_people(places: PackedVector3Array) -> void:
	for material: ShaderMaterial in [surface, goods] as Array[ShaderMaterial]:
		material.set_shader_parameter(&"people", places)
