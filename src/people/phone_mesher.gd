class_name PhoneMesher
extends RefCounted
## Telefon in der Hand, mit leuchtendem Bildschirm. Die Vorderseite zeigt nach -X.

const _SIZE: Vector3 = Vector3(0.0085, 0.148, 0.071)

static var _mesh: ArrayMesh


static func shared() -> ArrayMesh:
	if _mesh == null:
		_mesh = _build()
	return _mesh


static func _build() -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	var body: SurfaceBuilder = SurfaceBuilder.new()
	ShapeKit.rounded_box(body, Transform3D.IDENTITY, _SIZE, 0.0035, Color(0.03, 0.03, 0.035))
	var case: StandardMaterial3D = StandardMaterial3D.new()
	case.albedo_color = Color(0.03, 0.03, 0.035)
	case.roughness = 0.35
	body.append_to(mesh, case)
	var screen: SurfaceBuilder = SurfaceBuilder.new()
	var half: Vector3 = Vector3(_SIZE.x * 0.5 + 0.0004, _SIZE.y * 0.5 - 0.006, _SIZE.z * 0.5 - 0.004)
	screen.add_quad(
		Vector3(-half.x, half.y, -half.z), Vector3(-half.x, half.y, half.z), Vector3(-half.x, -half.y, half.z),
		Vector3(-half.x, -half.y, -half.z), Rect2(0.0, 0.0, 1.0, 1.0), Color.WHITE
	)
	var glow: StandardMaterial3D = StandardMaterial3D.new()
	glow.albedo_color = Color(0.02, 0.02, 0.025)
	glow.roughness = 0.12
	glow.emission_enabled = true
	glow.emission = Color(0.62, 0.74, 0.9)
	glow.emission_energy_multiplier = 0.55
	screen.append_to(mesh, glow)
	return mesh
