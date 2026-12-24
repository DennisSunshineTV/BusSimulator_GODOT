class_name DepotStage
extends Node3D
## Betriebshof als Bühne der Fahrzeugauswahl: Hof, Halle mit Toren, Stellplätze.

const _LENS_SHADER: Shader = preload("res://src/world/props/lamp_lens.gdshader")
const _YARD: Vector2 = Vector2(120.0, 90.0)
const _HALL_BACK: float = -20.0
const _HALL_HEIGHT: float = 7.2
const _GATES: int = 6
const _GATE_PITCH: float = 7.6

var _materials: MaterialLibrary


func build(materials: MaterialLibrary) -> void:
	_materials = materials
	_plane(Vector2(900.0, 900.0), SurfaceRecipes.GRASS, -0.06)
	_plane(_YARD, SurfaceRecipes.ASPHALT, 0.0)
	_add_markings()
	_add_hall()
	_add_fence()
	_add_lamps()


func _plane(size: Vector2, material: StringName, height: float) -> void:
	var mesh: PlaneMesh = PlaneMesh.new()
	mesh.size = size
	_add_mesh(mesh, _materials.get_world_mapped(material), Vector3(0.0, height, 0.0))


func _add_mesh(mesh: Mesh, material: Material, at: Vector3) -> void:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	add_child(node)


func _box(size: Vector3, material: Material, at: Vector3) -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	_add_mesh(mesh, material, at)


static func _plain(color: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _add_markings() -> void:
	var white: StandardMaterial3D = _plain(Color(0.72, 0.72, 0.7), 0.7)
	for line: int in 13:
		_box(Vector3(0.12, 0.006, 15.0), white, Vector3((line - 6) * 4.2 + 23.0, 0.002, 26.0))
	_box(Vector3(70.0, 0.006, 0.12), white, Vector3(0.0, 0.002, -12.0))


func _add_hall() -> void:
	var width: float = _GATES * _GATE_PITCH + 4.0
	var plaster: Material = _materials.get_world_mapped(SurfaceRecipes.PLASTER)
	var concrete: Material = _materials.get_world_mapped(SurfaceRecipes.CONCRETE)
	var cladding: StandardMaterial3D = _plain(Color(0.34, 0.38, 0.42), 0.45, 0.35)
	var gate: StandardMaterial3D = _plain(Color(0.62, 0.64, 0.65), 0.5, 0.2)
	var dark: StandardMaterial3D = _plain(Color(0.03, 0.035, 0.04), 0.08)
	_box(Vector3(width, _HALL_HEIGHT, 16.0), plaster, Vector3(0.0, _HALL_HEIGHT * 0.5, _HALL_BACK - 8.0))
	_box(Vector3(width + 0.4, 0.5, 16.4), concrete, Vector3(0.0, 0.2, _HALL_BACK - 8.0))
	_box(Vector3(width + 0.5, 1.5, 0.3), cladding, Vector3(0.0, _HALL_HEIGHT - 0.55, _HALL_BACK + 0.12))
	# Trapezblech der Attika.
	for rib: int in floori(width / 0.35):
		_box(
			Vector3(0.09, 1.44, 0.05), cladding,
			Vector3(-width * 0.5 + 0.2 + rib * 0.35, _HALL_HEIGHT - 0.55, _HALL_BACK + 0.29)
		)
	for number: int in _GATES:
		var x: float = (number - (_GATES - 1) * 0.5) * _GATE_PITCH
		_box(Vector3(4.7, 4.9, 0.1), dark, Vector3(x, 2.45, _HALL_BACK + 0.02))
		for panel: int in 7:
			var is_window: bool = panel == 3
			_box(
				Vector3(4.4, 0.62, 0.08), dark if is_window else gate,
				Vector3(x, 0.38 + panel * 0.645, _HALL_BACK + 0.07)
			)
		for side: float in [-1.0, 1.0] as Array[float]:
			_box(Vector3(0.22, 5.0, 0.2), concrete, Vector3(x + side * 2.42, 2.5, _HALL_BACK + 0.08))
		var label: Label3D = LabelSpec.create(
			str(number + 1), Vector3(x, 5.35, _HALL_BACK + 0.02), Basis.IDENTITY, 0.42, 1.0,
			Color(0.15, 0.17, 0.2)
		).instantiate()
		add_child(label)


func _add_fence() -> void:
	var steel: StandardMaterial3D = _plain(Color(0.2, 0.3, 0.24), 0.5, 0.3)
	var posts: MultiMesh = MultiMesh.new()
	posts.transform_format = MultiMesh.TRANSFORM_3D
	var bar: BoxMesh = BoxMesh.new()
	bar.size = Vector3(0.025, 1.8, 0.025)
	posts.mesh = bar
	const SPACING: float = 0.14
	var count: int = floori(_YARD.y / SPACING)
	posts.instance_count = count * 2
	for index: int in count * 2:
		var side: float = -1.0 if index < count else 1.0
		var z: float = (index % count) * SPACING - _YARD.y * 0.5
		posts.set_instance_transform(
			index, Transform3D(Basis.IDENTITY, Vector3(side * _YARD.x * 0.5, 0.95, z))
		)
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = posts
	node.material_override = steel
	add_child(node)
	for side: float in [-1.0, 1.0] as Array[float]:
		for height: float in [0.3, 1.7] as Array[float]:
			_box(Vector3(0.05, 0.05, _YARD.y), steel, Vector3(side * _YARD.x * 0.5, height, 0.0))


func _add_lamps() -> void:
	var steel: StandardMaterial3D = _plain(Color(0.5, 0.52, 0.53), 0.45, 0.6)
	var lens: ShaderMaterial = ShaderMaterial.new()
	lens.shader = _LENS_SHADER
	var heads: PackedVector3Array = []
	for x: float in [-28.0, 0.0, 28.0] as Array[float]:
		var pole: CylinderMesh = CylinderMesh.new()
		pole.top_radius = 0.06
		pole.bottom_radius = 0.1
		pole.height = 9.0
		_add_mesh(pole, steel, Vector3(x, 4.5, 34.5))
		_box(Vector3(1.6, 0.12, 0.35), steel, Vector3(x, 9.0, 34.3))
		_box(Vector3(1.4, 0.02, 0.25), lens, Vector3(x, 8.93, 34.3))
		heads.append(Vector3(x, 8.9, 34.0))
	# Strahler über den Hallentoren.
	for x: float in [-15.2, 0.0, 15.2] as Array[float]:
		_box(Vector3(0.7, 0.1, 0.5), steel, Vector3(x, 6.6, _HALL_BACK + 0.5))
		_box(Vector3(0.6, 0.02, 0.4), lens, Vector3(x, 6.54, _HALL_BACK + 0.5))
		heads.append(Vector3(x, 6.5, _HALL_BACK + 1.2))
	var lights: LampLights = LampLights.new()
	lights.mounting_height = 9.0
	add_child(lights)
	var places: PackedVector3Array = []
	for head: Vector3 in heads:
		places.append(global_transform * head)
	lights.add_group(self, places)
