class_name PersonMaterials
extends RefCounted
## Materialien eines Menschen; Shader und Texturen teilen sich alle.

const _BODY: Shader = preload("res://src/people/person.gdshader")
const _HAIR: Shader = preload("res://src/people/hair.gdshader")
const _EYES: PackedColorArray = [
	Color(0.3, 0.19, 0.11), Color(0.36, 0.46, 0.55), Color(0.35, 0.4, 0.3), Color(0.2, 0.12, 0.07),
	Color(0.45, 0.52, 0.56), Color(0.4, 0.32, 0.18),
]


static func create_body(shape: PersonShape) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _BODY
	var folds: ORMMaterial3D = MaterialLibrary.shared().get_material(SurfaceRecipes.FOLDS)
	material.set_shader_parameter(&"fold_normal", folds.normal_texture)
	material.set_shader_parameter(&"fold_orm", folds.orm_texture)
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = shape.number * 17 + 3
	var is_dark: bool = shape.skin.v < PersonShape.DARK_SKIN
	material.set_shader_parameter(&"eye_color", _EYES[3 if is_dark else random.randi_range(0, _EYES.size() - 1)])
	material.set_shader_parameter(&"hair_color", shape.hair_color)
	var nose: Vector2 = HeadForm.nose_of(shape)
	material.set_shader_parameter(&"nose_tip", Vector3(0.0, nose.x, 0.47))
	material.set_shader_parameter(&"nose_width", nose.y)
	material.set_shader_parameter(&"lip_size", HeadForm.lips_of(shape))
	material.set_shader_parameter(&"eye_size", 1.0 + 0.13 * shape.childishness() + (0.05 if shape.curves > 0.4 else 0.0))
	material.set_shader_parameter(&"beard", shape.beard)
	material.set_shader_parameter(&"age", [0.0, 0.0, random.randf_range(0.1, 0.45), 1.0][shape.age])
	material.set_shader_parameter(&"feminine", clampf(shape.curves * 1.2, 0.0, 1.0))
	var wears_makeup: bool = shape.curves > 0.4 and shape.age != PersonShape.Age.CHILD and random.randf() < 0.6
	material.set_shader_parameter(&"makeup", random.randf_range(0.3, 0.9) if wears_makeup else 0.0)
	material.set_shader_parameter(&"rhythm", random.randf())
	material.set_shader_parameter(&"mood", random.randf_range(-0.4, 1.0))
	material.set_shader_parameter(&"pattern", shape.pattern)
	material.set_shader_parameter(&"pattern_color", shape.inner_color)
	material.set_shader_parameter(&"quilted", 1.0 if shape.is_quilted else 0.0)
	material.set_shader_parameter(&"is_trainer", 1.0 if shape.has_trainers else 0.0)
	material.set_shader_parameter(&"sole_color", Color(0.78, 0.78, 0.76) if shape.has_trainers else Color(0.07, 0.06, 0.055))
	return material


static func create_hair(shape: PersonShape) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _HAIR
	material.set_shader_parameter(&"curl", 1.0 if shape.hair == PersonShape.Hair.CURLY else 0.0)
	return material
