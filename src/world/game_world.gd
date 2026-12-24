class_name GameWorld
extends GameScene
## Die Spielwelt Ochtendung – Bassenheim.

const _START_STOP: String = "Plaidter Straße"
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


func prepare(progress: LoadProgress) -> void:
	progress.report(0.0, "Weltdaten werden gelesen")
	await _load_data()
	_plots = index.plots
	progress.report(_LOAD_SHARE, "Oberflächen werden berechnet")
	var surfaces: LoadProgress = LoadProgress.new()
	surfaces.updated.connect(
		func(fraction: float, text: String) -> void:
			progress.report(lerpf(_LOAD_SHARE, _MATERIAL_SHARE, fraction), text)
	)
	await MaterialLibrary.shared().build(surfaces, get_tree())
	_materials.create(data)
	_materials.crops.apply(Atmosphere.day)
	_materials.build_kits()
	progress.report(_MATERIAL_SHARE, "Bäume wachsen")
	_library = await VegetationLibrary.build(get_tree())
	MaterialLibrary.shared().release_images()
	if GameSession.is_driving:
		progress.report(_MATERIAL_SHARE, "Bus wird bereitgestellt")
		drive = BusDrive.new()
		drive.mirror_environment = environment_rig.create_plain_environment()
		add_child(drive)
		await drive.prepare(data, index, _plots, _materials)
		_shelter_bus()
		drive.menu_requested.connect(_return_to_menu)
	else:
		_place_camera()
	_add_horizon()
	_ground_detail = GroundDetailLayer.new(data, index, _plots)
	add_child(GrassField.new(data, _materials, _ground_detail))
	add_child(_lamp_lights)
	_shelter_lights.mounting_height = 2.4
	_shelter_lights.pool_share = 0.15
	_shelter_lights.has_shadows = false
	add_child(_shelter_lights)
	streamer.setup(data.bounds(), _create_layers())
	Graphics.profile_changed.connect(_apply_profile)
	_apply_profile(Graphics.profile)
	add_child(streamer)
	streamer.update_focus(drive.bus.focus() if drive != null else camera.global_position)
	var reach: float = INF if LaunchOptions.current().is_automated() else _READY_DISTANCE
	var share: float = 0.0
	while share < 1.0 or (drive != null and not drive.is_ready_to_drive()):
		share = streamer.progress(reach)
		progress.report(lerpf(_MATERIAL_SHARE, 1.0, share), "Umgebung wird aufgebaut")
		await get_tree().process_frame
	if drive != null:
		drive.begin()
	Atmosphere.is_running = not LaunchOptions.current().is_automated()


func _process(_delta: float) -> void:
	_materials.crops.apply(Atmosphere.day)


## Im Bus regnet und schneit es nicht.
func _shelter_bus() -> void:
	const JOINT: float = 0.6
	for section: BusSection in drive.bus.sections:
		var length: float = section.segment.back - section.segment.front + JOINT
		environment_rig.add_shelter(section, AABB(
			Vector3(-BusSpec.WIDTH * 0.5, 0.3, -length * 0.5),
			Vector3(BusSpec.WIDTH, drive.bus.spec.height - 0.3, length)
		))


func _return_to_menu() -> void:
	SceneLoader.change_scene("res://src/menu/main_menu.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if drive != null and InputActions.is_triggered(event, InputActions.TOGGLE_FREE_CAMERA):
		drive.set_free_camera(camera, not camera.current)


func _load_data() -> void:
	ResourceLoader.load_threaded_request(WorldData.PATH)
	while ResourceLoader.load_threaded_get_status(WorldData.PATH) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	data = ResourceLoader.load_threaded_get(WorldData.PATH)
	var finished: Array[bool] = [false]
	Jobs.submit(
		func() -> WorldIndex: return WorldIndex.create(data),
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
	var canopy: CanopyLayer = CanopyLayer.new(data, _library.canopy_material, 12000.0)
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
	streamer.set_distance_scale(clampf(profile.view_distance / _REFERENCE_VIEW, 0.5, 1.5))
	_library.set_detail(profile.tree_detail)


func _add_horizon() -> void:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Horizon"
	node.mesh = HorizonMesh.build(data, _materials.horizon)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)


func _place_camera() -> void:
	var view: TestView = _view_at_stop("start", _START_STOP, 0)
	camera.look_at_from_position(view.position, view.target)


## Blick entlang der Straße an der [param number]-ten Haltestelle dieses Namens.
func _view_at_stop(id: String, stop_name: String, number: int) -> TestView:
	var found: int = 0
	for stop: BusStop in data.bus_stops:
		if stop.name != stop_name:
			continue
		if found == number:
			var toward: Vector3 = Vector3(stop.facing.x, 0.0, stop.facing.y)
			var along: Vector3 = toward.cross(Vector3.UP)
			return TestView.new(
				id, stop.position + toward * 2.2 + along * 14.0 + Vector3.UP * 2.1,
				stop.position + toward * 1.2 - along * 30.0 + Vector3.UP * 1.4, 215.0
			)
		found += 1
	return _view(id, Vector2(-2418, 500), 2.0, Vector2(-2480, 540), 1.0, 215.0)


func test_views() -> Array[TestView]:
	if drive != null:
		return drive.test_views()
	return [
		_view_at_stop("street", _START_STOP, 1),
		_view_at_stop("stop", _START_STOP, 0),
		_view("junction", Vector2(-2415, 565), 32.0, Vector2(-2452, 515), 0.0, 215.0),
		_view("rural", Vector2(-1190, 755), 3.0, Vector2(-1250, 790), 1.0, 235.0),
		_view("church", Vector2(2590, -640), 14.0, Vector2(2530, -690), 3.0, 200.0),
		_view("interchange", Vector2(3300, -120), 130.0, Vector2(3950, -600), 0.0, 215.0),
		_view("panorama", Vector2(-1500, 900), 90.0, Vector2(-2700, 500), 0.0, 230.0),
		_view("forest", Vector2(-4085, 755), 2.4, Vector2(-4061, 782), 2.0, 215.0),
		_view("parking", Vector2(-2075, 125), 1.7, Vector2(-2060, 112), 1.0, 215.0),
		_view("works", Vector2(-1700, 480), 50.0, Vector2(-1450, 330), 0.0, 215.0),
		_view("shops", Vector2(-2486, 533), 2.6, Vector2(-2499, 532), 2.0, 100.0),
		_view("playground", Vector2(-2300, 605), 2.4, Vector2(-2285, 620), 1.0, 215.0),
		_view("cemetery", Vector2(-2790, 290), 14.0, Vector2(-2745, 265), 0.0, 160.0),
		_view("court", Vector2(2100, 125), 4.0, Vector2(2100, 145), 0.5, 215.0),
		_view_at_bridge("bridge"),
		_view_at_stream("stream", Vector2(-4061, 782)),
		_view_at_point("town_sign", WorldTypes.PointKind.CITY_LIMIT, 0, 9.0),
		_view_at_point("speed_sign", WorldTypes.PointKind.SPEED_LIMIT, 1, 8.0),
		_view_at_point("street_sign", WorldTypes.PointKind.STREET_NAME, 4, 5.0),
		_view_at_point("give_way", WorldTypes.PointKind.GIVE_WAY, 3, 9.0),
		_view_at_point("power", WorldTypes.PointKind.POWER_TOWER, 6, 70.0),
		_view_at_shelter("shelter"),
	]


func show_view(view: TestView) -> void:
	if drive != null:
		drive.show_view(view, camera)
		_place_sun(view.sun_azimuth)
		await get_tree().create_timer(1.0).timeout
		return
	camera.set_process(false)
	camera.look_at_from_position(view.position, view.target)
	_place_sun(view.sun_azimuth)
	streamer.update_focus(view.position)
	while not streamer.is_idle():
		await get_tree().process_frame


func _place_sun(azimuth: float) -> void:
	Atmosphere.place_sun(azimuth)
	environment_rig.refresh()


## Messfahrt mit 100 km/h quer durch Ochtendung.
func place_benchmark_camera(seconds: float) -> void:
	if drive != null:
		drive.drive_benchmark()
		return
	const SPEED: float = 27.8
	camera.set_process(false)
	var direction: Vector2 = Vector2(0.94, -0.34).normalized()
	var from: Vector2 = Vector2(-2750.0, 640.0) + direction * SPEED * seconds
	var ahead: Vector2 = from + direction * 60.0
	camera.look_at_from_position(_above(from, 6.0), _above(ahead, 3.0))


## Blick auf das [param number]-te Objekt einer Art, von vorn aus [param distance] Metern.
func _view_at_point(
	id: String, kind: WorldTypes.PointKind, number: int, distance: float
) -> TestView:
	var found: Array[WorldPoint] = data.points.filter(
		func(point: WorldPoint) -> bool: return point.kind == kind
	)
	var point: WorldPoint = found[mini(number, found.size() - 1)]
	var front: Vector2 = point.facing.normalized() if point.facing.length() > 0.1 else Vector2.DOWN
	var place: Vector2 = Vector2(point.position.x, point.position.z)
	var from: Vector2 = place + front.rotated(0.35) * distance
	return _view(id, from, 2.2 + distance * 0.02, place, 2.2 + distance * 0.12, _sun_behind(front))


## Sonne im Rücken des Betrachters, innerhalb des Tagbogens.
func _sun_behind(front: Vector2) -> float:
	return clampf(rad_to_deg(atan2(front.x, -front.y)), 110.0, 250.0) if front.y > 0.0 else 180.0


## Schräger Blick auf die längste Brücke.
func _view_at_bridge(id: String) -> TestView:
	var longest: RoadSegment = null
	for road: RoadSegment in data.roads:
		if road.bridge and road.is_drivable() and (longest == null or road.length() > longest.length()):
			longest = road
	var middle: Vector3 = longest.points[floori(longest.points.size() * 0.5)]
	var along: Vector3 = (longest.points[-1] - longest.points[0]).normalized()
	var side: Vector3 = along.cross(Vector3.UP)
	return TestView.new(id, middle + side * 38.0 + along * 30.0 + Vector3.UP * 7.0, middle, 200.0)


## Bach in offener Wiese; im Wald verdecken Sträucher die Sicht.
func _view_at_stream(id: String, near: Vector2) -> TestView:
	const OPEN_REACH: float = 14.0
	var best: Vector3 = Vector3.INF
	for line: LinearFeature in data.linear_features:
		if line.kind != WorldTypes.LineKind.STREAM:
			continue
		for point: Vector3 in line.points:
			var place: Vector2 = Vector2(point.x, point.z)
			if place.distance_to(near) >= Vector2(best.x, best.z).distance_to(near):
				continue
			var is_open: bool = true
			for corner: Vector2 in [Vector2.ZERO, Vector2.ONE, -Vector2.ONE] as Array[Vector2]:
				is_open = is_open and (
					data.ground_at(place + corner * OPEN_REACH) == WorldTypes.Ground.MEADOW
				)
			if is_open:
				best = point
	var center: Vector2 = Vector2(best.x, best.z)
	return _view(id, center + Vector2(7.0, 5.0), 1.8, center, 0.0, 200.0)


func _view_at_shelter(id: String) -> TestView:
	for stop: BusStop in data.bus_stops:
		if stop.shelter:
			var toward: Vector3 = Vector3(stop.facing.x, 0.0, stop.facing.y)
			var along: Vector3 = Vector3.UP.cross(toward)
			return TestView.new(
				id, stop.position + toward * 5.0 - along * 3.0 + Vector3.UP * 1.8,
				stop.position - toward * 2.0 + along * 2.5 + Vector3.UP * 1.1, _sun_behind(stop.facing)
			)
	return _view_at_stop(id, _START_STOP, 0)


func _view(
	id: String, from: Vector2, height: float, to: Vector2, target_height: float, sun: float
) -> TestView:
	return TestView.new(id, _above(from, height), _above(to, target_height), sun)


func _above(position_2d: Vector2, height: float) -> Vector3:
	return Vector3(position_2d.x, data.height_at(position_2d) + height, position_2d.y)
