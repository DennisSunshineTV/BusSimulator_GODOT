class_name GameWorld
extends GameScene
## Die Spielwelt rund um Ochtendung, Bassenheim und Mülheim-Kärlich.

## Sichtweite, auf die die Ladeentfernungen der Ebenen ausgelegt sind.
const _REFERENCE_VIEW: float = 4000.0
## Steht alles in diesem Umkreis, kann die Fahrt beginnen; der Rest folgt im Hintergrund.
const _READY_DISTANCE: float = 900.0
const _LOAD_SHARE: float = 0.1
const _MATERIAL_SHARE: float = 0.4

var data: WorldData
var index: WorldIndex
var streamer: WorldStreamer = WorldStreamer.new()
## Laufende Fahrt oder [code]null[/code], wenn nur die freie Kamera unterwegs ist.
var drive: BusDrive

@onready var camera: FreeCamera = $FreeCamera
@onready var environment_rig: EnvironmentRig = $EnvironmentRig

var _materials: WorldMaterials = WorldMaterials.new()
var _library: VegetationLibrary
var _ground_detail: GroundDetailLayer
var _plots: PlotIndex
var _lamp_lights: LampLights = LampLights.new()
var _shelter_lights: LampLights = LampLights.new()
var _views: WorldViews
var _drive_views: DriveViews
var _surroundings: SurroundingsData
var _outskirts_index: WorldIndex
var _outskirts: WorldStreamer


func prepare(progress: LoadProgress) -> void:
	progress.report(0.0, "Weltdaten werden gelesen")
	_prepare_sounds()
	await _load_data()
	_plots = index.plots
	_views = WorldViews.new(data)
	progress.report(_LOAD_SHARE, "Oberflächen werden berechnet")
	var surfaces: LoadProgress = LoadProgress.new()
	surfaces.updated.connect(
		func(fraction: float, text: String) -> void:
			progress.report(lerpf(_LOAD_SHARE, _MATERIAL_SHARE, fraction), text)
	)
	await MaterialLibrary.shared().build(surfaces, get_tree())
	_materials.create(data)
	_materials.create_surroundings(_surroundings)
	_materials.crops.apply(Atmosphere.day)
	_materials.build_kits()
	progress.report(_MATERIAL_SHARE, "Bäume wachsen")
	_library = await VegetationLibrary.build(get_tree())
	MaterialLibrary.shared().release_images()
	if GameSession.is_driving:
		progress.report(_MATERIAL_SHARE, "Bus wird bereitgestellt")
		await SoundLibrary.build(BusDrive.needed_sounds(), get_tree())
		drive = BusDrive.new()
		drive.mirror_environment = environment_rig.create_plain_environment()
		add_child(drive)
		await drive.prepare(data, index, _plots, _materials)
		_drive_views = DriveViews.new(drive, index)
		_shelter_bus()
		drive.menu_requested.connect(_return_to_menu)
	else:
		var view: TestView = _views.start()
		camera.look_at_from_position(view.position, view.target)
	add_child(Surroundings.create(_surroundings, _materials, _library.canopy_material, _lamp_heads()))
	_ground_detail = GroundDetailLayer.new(data, index, _plots)
	add_child(GrassField.new(data, _materials, _ground_detail))
	add_child(Ambience.create(data, _surroundings.outskirts))
	add_child(_lamp_lights)
	_shelter_lights.mounting_height = 2.4
	_shelter_lights.pool_share = 0.15
	_shelter_lights.has_shadows = false
	add_child(_shelter_lights)
	streamer.setup(data.bounds(), _create_layers())
	_outskirts = Outskirts.create_streamer(
		_surroundings.outskirts, _outskirts_index, data.bounds(), _materials, _library
	)
	Graphics.profile_changed.connect(_apply_profile)
	_apply_profile(Graphics.profile)
	add_child(streamer)
	add_child(_outskirts)
	var focus: Vector3 = drive.bus.focus() if drive != null else camera.global_position
	streamer.update_focus(focus)
	_outskirts.update_focus(focus)
	var reach: float = INF if LaunchOptions.current().is_automated() else _READY_DISTANCE
	var share: float = 0.0
	while share < 1.0 or (drive != null and not drive.is_ready_to_drive()):
		share = streamer.progress(reach)
		progress.report(lerpf(_MATERIAL_SHARE, 1.0, share), "Umgebung wird aufgebaut")
		await get_tree().process_frame
	if drive != null:
		drive.begin()
	Atmosphere.is_running = not LaunchOptions.current().is_automated()


## Die Klänge entstehen nebenher; warten muss nur, wer sie braucht.
func _prepare_sounds() -> void:
	if GameSession.is_driving:
		SoundLibrary.request(BusDrive.needed_sounds())


func _process(_delta: float) -> void:
	_materials.crops.apply(Atmosphere.day)


## Im Bus und in den Geschäften regnet und schneit es nicht.
func _shelter_bus() -> void:
	const JOINT: float = 0.6
	for section: BusSection in drive.bus.sections:
		var length: float = section.segment.back - section.segment.front + JOINT
		environment_rig.add_shelter(section, AABB(
			Vector3(-BusSpec.WIDTH * 0.5, 0.3, -length * 0.5),
			Vector3(BusSpec.WIDTH, drive.bus.spec.height - 0.3, length)
		))
	drive.outing.interiors.opened.connect(func(interior: Interior) -> void:
		environment_rig.add_shelter(interior, interior.plan.enclosure()))


func _return_to_menu() -> void:
	SceneLoader.change_scene("res://src/menu/main_menu.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if drive != null and InputActions.is_triggered(event, InputActions.TOGGLE_FREE_CAMERA):
		drive.set_free_camera(camera, not camera.current)


func _load_data() -> void:
	data = await BackgroundFile.read(WorldData.PATH, "", get_tree()) as WorldData
	_surroundings = await BackgroundFile.read(SurroundingsData.PATH, "", get_tree()) as SurroundingsData
	Jobs.submit(
		func() -> WorldIndex: return WorldIndex.create(data),
		func(result: WorldIndex) -> void: index = result
	)
	Jobs.submit(
		func() -> WorldIndex: return WorldIndex.create(_surroundings.outskirts),
		func(result: WorldIndex) -> void: _outskirts_index = result
	)
	while index == null or _outskirts_index == null:
		await get_tree().process_frame


func _create_layers() -> Array[TileLayer]:
	var area: Rect2 = data.bounds()
	var far: MergedLayer = MergedLayer.new(
		TerrainLayer.new(data, _materials.terrain, 8, 12000.0), area, 4
	)
	# Bei tiefer Sonne reicht der Schatten einer Kuppe bis hierher.
	var middle: MergedLayer = MergedLayer.new(
		TerrainLayer.new(data, _materials.terrain, 2, 1500.0), area, 2, true
	)
	var near: TerrainLayer = TerrainLayer.new(data, _materials.terrain, 1, 450.0)
	middle.replaces = far
	near.replaces = middle
	var canopy: MergedLayer = MergedLayer.new(
		CanopyLayer.new(data, _library.canopy_material, 12000.0), area, 4
	)
	var trees: TreePlacer = TreePlacer.new(data, index, _plots)
	var far_trees: TreeLayer = TreeLayer.new(trees, _library, TreeLayer.Stage.IMAGE)
	far_trees.replaces = canopy
	return [
		far, middle, near, _ground_detail,
		RoadLayer.new(index, _materials, 2200.0),
		RoadsideLayer.new(index, _materials, 900.0),
		YardLayer.new(data, index, _materials, 1100.0),
		BuildingLayer.new(data, index, _materials, false, 3500.0),
		BuildingLayer.new(data, index, _materials, true, 260.0),
		canopy, far_trees,
		TreeLayer.new(trees, _library, TreeLayer.Stage.REDUCED),
		TreeLayer.new(trees, _library, TreeLayer.Stage.FULL),
		PropLayer.new(data, index, _materials, 420.0, _lamp_lights, _shelter_lights),
		PlotLayer.new(data, index, _plots, _materials, 300.0),
		YardDetailLayer.new(data, index, _materials, 340.0),
		FixtureLayer.new(data, index, _materials, 340.0),
		CarLayer.new(CarPlacer.new(data, index, _plots), 300.0),
		PowerLayer.new(data, index, _materials, 3000.0),
		WaterLayer.new(index, _materials, 1200.0),
	]


## Sichtweiten der Inhalte folgen der Qualitätsstufe.
func _apply_profile(profile: GraphicsProfile) -> void:
	var scale_factor: float = clampf(profile.view_distance / _REFERENCE_VIEW, 0.5, 1.5)
	streamer.set_distance_scale(scale_factor)
	_outskirts.set_distance_scale(scale_factor)
	_library.set_detail(profile.tree_detail)


func _lamp_heads() -> PackedVector3Array:
	var result: PackedVector3Array = []
	for point: WorldPoint in data.points:
		if point.kind == WorldTypes.PointKind.LAMP:
			result.append(PropLayer.lamp_head(point.position, point.facing))
	return result


func test_views() -> Array[TestView]:
	return _drive_views.all() if drive != null else _views.all()


func show_view(view: TestView) -> void:
	Atmosphere.place_sun(view.sun_azimuth)
	environment_rig.refresh()
	if drive != null:
		_drive_views.show(view, camera)
		await get_tree().create_timer(1.0).timeout
		return
	camera.set_process(false)
	camera.look_at_from_position(view.position, view.target)
	streamer.update_focus(view.position)
	_outskirts.update_focus(view.position)
	while not streamer.is_idle() or _outskirts.open_count() > 0:
		await get_tree().process_frame


## Messfahrt: mit Bus im Cockpit nach Bassenheim, sonst im Tiefflug durch Ochtendung.
func place_benchmark_camera(seconds: float) -> void:
	if drive != null:
		_drive_views.drive_benchmark()
		return
	var view: TestView = _views.on_benchmark(seconds)
	camera.set_process(false)
	camera.look_at_from_position(view.position, view.target)
