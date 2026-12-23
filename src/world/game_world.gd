class_name GameWorld
extends GameScene
## Die Spielwelt Ochtendung – Bassenheim.

const _START_STOP: String = "Plaidter Straße"
## Sichtweite, auf die die Ladeentfernungen der Ebenen ausgelegt sind.
const _REFERENCE_VIEW: float = 4000.0
const _LOAD_SHARE: float = 0.1
const _MATERIAL_SHARE: float = 0.4

var data: WorldData
var index: WorldIndex
var streamer: WorldStreamer = WorldStreamer.new()

@onready var camera: FreeCamera = $FreeCamera
@onready var environment_rig: EnvironmentRig = $EnvironmentRig

var _materials: WorldMaterials = WorldMaterials.new()


func prepare(progress: LoadProgress) -> void:
	progress.report(0.0, "Weltdaten werden gelesen")
	await _load_data()
	progress.report(_LOAD_SHARE, "Oberflächen werden berechnet")
	var surfaces: LoadProgress = LoadProgress.new()
	surfaces.updated.connect(
		func(fraction: float, text: String) -> void:
			progress.report(lerpf(_LOAD_SHARE, _MATERIAL_SHARE, fraction), text)
	)
	await MaterialLibrary.shared().build(surfaces, get_tree())
	_materials.create(data)
	MaterialLibrary.shared().release_images()

	_place_camera()
	_add_horizon()
	streamer.setup(data.bounds(), _create_layers())
	Graphics.profile_changed.connect(_apply_profile)
	_apply_profile(Graphics.profile)
	add_child(streamer)
	streamer.update_focus(camera.global_position)
	while not streamer.is_idle():
		progress.report(
			lerpf(_MATERIAL_SHARE, 1.0, streamer.progress()), "Umgebung wird aufgebaut"
		)
		await get_tree().process_frame


func _load_data() -> void:
	var finished: Array[bool] = [false]
	Jobs.submit(
		func() -> WorldIndex:
			data = ResourceLoader.load(WorldData.PATH)
			return WorldIndex.create(data),
		func(result: WorldIndex) -> void:
			index = result
			finished[0] = true
	)
	while not finished[0]:
		await get_tree().process_frame


func _create_layers() -> Array[TileLayer]:
	var far: TerrainLayer = TerrainLayer.new(data, _materials.terrain, 8, 12000.0)
	var middle: TerrainLayer = TerrainLayer.new(data, _materials.terrain, 2, 1500.0)
	var near: TerrainLayer = TerrainLayer.new(data, _materials.terrain, 1, 450.0)
	middle.replaces = far
	near.replaces = middle
	return [
		far, middle, near,
		RoadLayer.new(data, index, _materials, 2200.0),
		BuildingLayer.new(data, index, _materials, false, 3500.0),
		BuildingLayer.new(data, index, _materials, true, 260.0),
	]


## Sichtweiten der Inhalte folgen der Qualitätsstufe.
func _apply_profile(profile: GraphicsProfile) -> void:
	streamer.set_distance_scale(clampf(profile.view_distance / _REFERENCE_VIEW, 0.5, 1.5))


func _add_horizon() -> void:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Horizon"
	node.mesh = HorizonMesh.build(data, _materials.horizon)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)


func _place_camera() -> void:
	for stop: BusStop in data.bus_stops:
		if stop.name == _START_STOP:
			var toward: Vector3 = Vector3(stop.facing.x, 0.0, stop.facing.y)
			var along: Vector3 = toward.cross(Vector3.UP)
			camera.look_at_from_position(
				stop.position + toward * 1.7 + along * 9.0 + Vector3.UP * 2.1,
				stop.position + toward * 2.5 - along * 30.0 + Vector3.UP * 1.2
			)
			return


func test_views() -> Array[TestView]:
	return [
		_view("street", Vector2(-2418, 500), 1.9, Vector2(-2480, 540), 1.0, 215.0),
		_view("junction", Vector2(-2415, 565), 32.0, Vector2(-2452, 515), 0.0, 215.0),
		_view("rural", Vector2(-420, 40), 2.0, Vector2(300, -120), 0.0, 235.0),
		_view("church", Vector2(2590, -640), 14.0, Vector2(2530, -690), 3.0, 200.0),
		_view("interchange", Vector2(3300, -120), 130.0, Vector2(3950, -600), 0.0, 215.0),
		_view("panorama", Vector2(-1500, 900), 90.0, Vector2(-2700, 500), 0.0, 230.0),
		_view("bridge", Vector2(-1105, 30), 5.0, Vector2(-1140, -10), 5.0, 200.0),
	]


func show_view(view: TestView) -> void:
	camera.set_process(false)
	camera.look_at_from_position(view.position, view.target)
	environment_rig.sun_azimuth = view.sun_azimuth
	environment_rig.sun_elevation = 55.0 * sin(deg_to_rad(view.sun_azimuth - 90.0))
	streamer.update_focus(view.position)
	while not streamer.is_idle():
		await get_tree().process_frame


## Messfahrt mit 100 km/h quer durch Ochtendung.
func place_benchmark_camera(seconds: float) -> void:
	const SPEED: float = 27.8
	camera.set_process(false)
	var direction: Vector2 = Vector2(0.94, -0.34).normalized()
	var from: Vector2 = Vector2(-2750.0, 640.0) + direction * SPEED * seconds
	var ahead: Vector2 = from + direction * 60.0
	camera.look_at_from_position(_above(from, 6.0), _above(ahead, 3.0))


func _view(
	id: String, from: Vector2, height: float, to: Vector2, target_height: float, sun: float
) -> TestView:
	return TestView.new(id, _above(from, height), _above(to, target_height), sun)


func _above(position_2d: Vector2, height: float) -> Vector3:
	return Vector3(position_2d.x, data.height_at(position_2d) + height, position_2d.y)
