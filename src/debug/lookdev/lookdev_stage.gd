class_name LookdevStage
extends GameScene
## Render-Prüfstand: dauerhaftes Entwicklerwerkzeug zur Beurteilung von Material,
## Licht, Schatten, Detailstufen und Leistung unter reproduzierbaren Bedingungen.
##
## Aufbau: Straßenquerschnitt, Materialkugeln mit Graukarte, überdachter Bereich mit
## Kunstlicht (indirektes Licht, Verdeckung) und ein Feld aus vielen Objekten (LOD).

const CAMERA_TARGET: Vector3 = Vector3(0.0, 1.0, -6.0)

const _GROUND_SIZE: float = 1200.0
const _ROAD_WIDTH: float = 6.5
const _ROAD_LENGTH: float = 400.0
const _KERB_WIDTH: float = 0.15
const _KERB_HEIGHT: float = 0.12
## Der Gehweg liegt 1 cm unter der Bordsteinkante.
const _SIDEWALK_TOP: float = 0.11
const _SIDEWALK_WIDTH: float = 2.5
const _SAMPLE_RADIUS: float = 0.5
const _SAMPLE_SPACING: float = 1.5
const _FIELD_COLUMNS: int = 60
const _FIELD_ROWS: int = 60
const _FIELD_SPACING: float = 6.0
const _SUN_DEGREES_PER_SECOND: float = 12.0

@onready var camera: FreeCamera = $FreeCamera
@onready var _environment_rig: EnvironmentRig = $EnvironmentRig

var _materials: MaterialLibrary = MaterialLibrary.shared()
var _benchmark_path: Curve3D

## Dauer einer Kamerarunde im Benchmark.
const _LAP_SECONDS: float = 8.0


func prepare(progress: LoadProgress) -> void:
	await _materials.build(progress, get_tree())
	_build_ground()
	_build_samples()
	_build_grey_cards()
	_build_shelter()
	_build_field()
	await get_tree().process_frame


func _process(delta: float) -> void:
	var direction: float = Input.get_axis(InputActions.SUN_EARLIER, InputActions.SUN_LATER)
	if direction != 0.0:
		var azimuth: float = clampf(
			_environment_rig.sun_azimuth + direction * _SUN_DEGREES_PER_SECOND * delta, 85.0, 275.0
		)
		_set_sun(azimuth)


func test_views() -> Array[TestView]:
	return [
		TestView.new("overview", Vector3(0, 2.2, 4), Vector3(0, 1.3, -6), 215.0),
		TestView.new("materials", Vector3(1.6, 1.5, -2.2), Vector3(2.2, 1.05, -4.9), 215.0),
		TestView.new("asphalt", Vector3(-2, 1.1, 1.5), Vector3(-2.6, 0, -0.6), 215.0),
		TestView.new("shelter", Vector3(4.5, 1.7, -10.2), Vector3(-6, 1.4, -13), 215.0),
		TestView.new("evening", Vector3(14, 2.6, 3), Vector3(-10, 1.2, -8), 262.0),
	]


func show_view(view: TestView) -> void:
	camera.look_at_from_position(view.position, view.target)
	_set_sun(view.sun_azimuth)
	await get_tree().process_frame


func place_benchmark_camera(seconds: float) -> void:
	if _benchmark_path == null:
		_benchmark_path = create_camera_path()
	var length: float = _benchmark_path.get_baked_length()
	var travelled: float = fposmod(seconds / _LAP_SECONDS, 1.0) * length
	camera.look_at_from_position(_benchmark_path.sample_baked(travelled, true), CAMERA_TARGET)


## Kreisbahn um den Prüfstand für den Benchmark.
func create_camera_path() -> Curve3D:
	var path: Curve3D = Curve3D.new()
	for step: int in 25:
		var angle: float = TAU * step / 24.0
		var radius: float = 11.0 + 14.0 * (0.5 - 0.5 * cos(angle))
		var height: float = 2.0 + 5.0 * (0.5 - 0.5 * cos(angle))
		path.add_point(CAMERA_TARGET + Vector3(sin(angle) * radius, height, cos(angle) * radius))
	return path


## Tagesbogen im Frühjahr: Aufgang bei 90°, Höchststand 55° im Süden.
func _set_sun(azimuth: float) -> void:
	_environment_rig.sun_azimuth = azimuth
	_environment_rig.sun_elevation = 55.0 * sin(deg_to_rad(azimuth - 90.0))


func _build_ground() -> void:
	var ground: PlaneMesh = PlaneMesh.new()
	ground.size = Vector2(_GROUND_SIZE, _GROUND_SIZE)
	_add_mesh(ground, _materials.get_world_mapped(SurfaceRecipes.GRASS), Vector3(0, -0.02, 0))

	var road: PlaneMesh = PlaneMesh.new()
	road.size = Vector2(_ROAD_LENGTH, _ROAD_WIDTH)
	_add_mesh(road, _materials.get_world_mapped(SurfaceRecipes.ASPHALT), Vector3.ZERO)

	var concrete: Material = _materials.get_world_mapped(SurfaceRecipes.CONCRETE)
	for side: float in [-1.0, 1.0] as Array[float]:
		var kerb_z: float = side * (_ROAD_WIDTH + _KERB_WIDTH) * 0.5
		_add_box(
			Vector3(_ROAD_LENGTH, _KERB_HEIGHT * 2.0, _KERB_WIDTH), concrete, Vector3(0, 0, kerb_z)
		)
		var walk_z: float = side * (_ROAD_WIDTH * 0.5 + _KERB_WIDTH + _SIDEWALK_WIDTH * 0.5)
		_add_box(
			Vector3(_ROAD_LENGTH, _SIDEWALK_TOP * 2.0, _SIDEWALK_WIDTH),
			concrete,
			Vector3(0, 0, walk_z)
		)


func _build_samples() -> void:
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = _SAMPLE_RADIUS
	sphere.height = _SAMPLE_RADIUS * 2.0
	sphere.radial_segments = 96
	sphere.rings = 48
	var sphere_with_lods: ArrayMesh = MeshLodBuilder.with_lods(sphere)
	var surfaces: Array[Material] = [
		_materials.get_world_mapped(SurfaceRecipes.ASPHALT),
		_materials.get_world_mapped(SurfaceRecipes.CONCRETE),
		_materials.get_world_mapped(SurfaceRecipes.PLASTER),
		_materials.get_world_mapped(SurfaceRecipes.GRASS),
		_materials.get_world_mapped(SurfaceRecipes.FABRIC),
		_materials.get_material(MaterialLibrary.PAINT_YELLOW),
		_materials.get_material(MaterialLibrary.CHROME),
		_materials.get_material(MaterialLibrary.RUBBER),
		_materials.get_material(MaterialLibrary.GLASS),
	]
	var concrete: Material = _materials.get_world_mapped(SurfaceRecipes.CONCRETE)
	var start: float = -_SAMPLE_SPACING * (surfaces.size() - 1.0) * 0.5
	for index: int in surfaces.size():
		var x: float = start + index * _SAMPLE_SPACING
		_add_box(Vector3(0.7, 0.5, 0.7), concrete, Vector3(x, _SIDEWALK_TOP + 0.25, -4.9))
		_add_mesh(
			sphere_with_lods,
			surfaces[index],
			Vector3(x, _SIDEWALK_TOP + 0.5 + _SAMPLE_RADIUS, -4.9)
		)


## Sechs Graufelder mit bekannter Reflexion (3–90 %), 18 % ist fotografisches Mittelgrau.
func _build_grey_cards() -> void:
	var reflectances: Array[float] = [0.03, 0.09, 0.18, 0.36, 0.59, 0.9]
	for index: int in reflectances.size():
		var material: StandardMaterial3D = StandardMaterial3D.new()
		var value: float = reflectances[index]
		material.albedo_color = Color(value, value, value).linear_to_srgb()
		material.roughness = 1.0
		_add_box(
			Vector3(0.4, 0.4, 0.03), material, Vector3(-1.0 + index * 0.4, _SIDEWALK_TOP + 0.2, -3.9)
		)


func _build_shelter() -> void:
	var plaster: Material = _materials.get_world_mapped(SurfaceRecipes.PLASTER)
	var concrete: Material = _materials.get_world_mapped(SurfaceRecipes.CONCRETE)
	var center: Vector3 = Vector3(0.0, 0.0, -12.0)
	_add_box(Vector3(14.0, 0.24, 6.0), concrete, center)
	_add_box(Vector3(14.0, 0.25, 6.0), concrete, center + Vector3(0, 3.25, 0))
	_add_box(Vector3(14.0, 3.1, 0.25), plaster, center + Vector3(0, 1.6, -2.85))
	_add_box(Vector3(0.25, 3.1, 5.6), plaster, center + Vector3(-6.85, 1.6, 0))
	for x: float in [-2.3, 2.3, 6.7] as Array[float]:
		_add_box(Vector3(0.3, 3.1, 0.3), concrete, center + Vector3(x, 1.6, 2.7))
	var lamp_material: Material = _materials.get_material(MaterialLibrary.LAMP)
	for x: float in [-4.5, 0.0, 4.5] as Array[float]:
		var lamp_position: Vector3 = center + Vector3(x, 3.09, -0.5)
		_add_box(Vector3(1.2, 0.05, 0.18), lamp_material, lamp_position)
		var light: SpotLight3D = SpotLight3D.new()
		light.light_color = Color(1.0, 0.86, 0.66)
		light.light_energy = 3.0
		light.spot_range = 7.0
		light.spot_angle = 65.0
		light.light_size = 0.15
		light.shadow_enabled = true
		light.distance_fade_enabled = true
		light.distance_fade_begin = 80.0
		light.distance_fade_length = 20.0
		add_child(light)
		light.position = lamp_position + Vector3.DOWN * 0.06
		light.rotation_degrees.x = -90.0


## 3600 Leitpfosten in Kacheln: prüft Instancing, Sichtbarkeitstest, LOD und Fernschatten.
func _build_field() -> void:
	var post: CylinderMesh = CylinderMesh.new()
	post.top_radius = 0.05
	post.bottom_radius = 0.06
	post.height = 1.0
	post.radial_segments = 48
	post.rings = 16
	var post_with_lods: ArrayMesh = MeshLodBuilder.with_lods(post)
	var tile: int = 10
	for tile_x: int in range(0, _FIELD_COLUMNS, tile):
		for tile_z: int in range(0, _FIELD_ROWS, tile):
			var instances: MultiMesh = MultiMesh.new()
			instances.transform_format = MultiMesh.TRANSFORM_3D
			instances.mesh = post_with_lods
			instances.instance_count = tile * tile
			for index: int in tile * tile:
				var column: int = index % tile
				var row: int = floori(index / float(tile))
				instances.set_instance_transform(
					index,
					Transform3D(
						Basis.IDENTITY, Vector3(column * _FIELD_SPACING, 0.5, -row * _FIELD_SPACING)
					)
				)
			var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
			node.multimesh = instances
			node.material_override = _materials.get_world_mapped(SurfaceRecipes.PLASTER)
			node.position = Vector3(
				(tile_x - _FIELD_COLUMNS * 0.5) * _FIELD_SPACING, 0.0, -22.0 - tile_z * _FIELD_SPACING
			)
			add_child(node)


func _add_box(size: Vector3, material: Material, at: Vector3) -> void:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	_add_mesh(box, material, at)


func _add_mesh(mesh: Mesh, material: Material, at: Vector3) -> void:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	add_child(node)
	node.position = at
