class_name MainMenu
extends GameScene
## Hauptmenü: links Linie, Abfahrt, Bus und Wetter, dahinter der Bus auf dem Betriebshof.

const _WORLD: String = "res://src/world/game_world.tscn"
const _TURN_DEGREES_PER_SECOND: float = 3.0
const _DRAG_DEGREES_PER_PIXEL: float = 0.25
const _STICK_DEGREES_PER_SECOND: float = 110.0
const _STICK_DEADZONE: float = 0.15
const _SLIDE_SECONDS: float = 0.22
const _SLIDE: float = 60.0
const _BUS_VIEW: String = "menu_"
const _PAGE_VIEW: String = "seite_"

@onready var camera: Camera3D = $Camera
@onready var environment_rig: EnvironmentRig = $EnvironmentRig

var column: MenuColumn = MenuColumn.new()

var _models: Array[BusModel] = []
var _root: Control = Control.new()
var _drawer: PanelContainer = PanelContainer.new()
var _pages: Dictionary[MenuColumn.Page, MenuPage] = {}
var _open_page: int = -1
var _slide: Tween
var _settings: SettingsMenu = SettingsMenu.new()
var _yaw: float = 38.0
var _pitch: float = 9.0
var _zoom: float = 1.0
var _distance: float = 14.0
## Breite, die das Menü links verdeckt.
var _covered: float = MenuColumn.WIDTH
var _is_dragging: bool = false


func prepare(progress: LoadProgress) -> void:
	await MaterialLibrary.shared().build(progress, get_tree())
	var stage: DepotStage = DepotStage.new()
	add_child(stage)
	# Die Halle liegt links neben dem Bus.
	stage.rotation.y = PI * 0.5
	stage.build(MaterialLibrary.shared())
	progress.report(0.9, "Busse werden bereitgestellt")
	await _create_models()
	Atmosphere.is_running = false
	if not Atmosphere.is_time_fixed:
		Atmosphere.apply_settings()
	environment_rig.refresh()
	_build_interface()
	_show_choice()
	column.focus_start()
	Graphics.profile_changed.connect(_apply_profile)
	_apply_profile(Graphics.profile)
	_distance = _wanted_distance()


func _apply_profile(profile: GraphicsProfile) -> void:
	camera.far = profile.view_distance


func _create_models() -> void:
	_models.resize(BusSpec.KEYS.size())
	for which: int in _models.size():
		Jobs.submit(
			BusModel.draft.bind(which as BusSpec.Id),
			func(sheet: BusModel.Blueprint) -> void: _models[which] = BusModel.create(sheet)
		)
	while null in _models:
		await get_tree().process_frame
	for model: BusModel in _models:
		add_child(model)
		# Der Bus steht mittig, damit die Kamera um ihn kreisen kann.
		model.position.z = -model.spec.length * 0.5
		model.preview()
		for index: int in model.bodies.size():
			var segment: BusSpec.Segment = model.spec.segments[index]
			var length: float = segment.back - segment.front
			environment_rig.add_shelter(model.bodies[index], AABB(
				Vector3(-BusSpec.WIDTH * 0.5, 0.0, -length * 0.5),
				Vector3(BusSpec.WIDTH, model.spec.height, length)
			))


func _build_interface() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiStyle.theme()
	layer.add_child(_root)
	UiStyle.frost(_drawer, 0, 44.0)
	UiStyle.add_right_edge(_drawer)
	_drawer.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_drawer.visible = false
	_root.add_child(_drawer)
	_root.add_child(column)
	_pages = {
		MenuColumn.Page.LINE: LinePage.new(),
		MenuColumn.Page.DEPARTURE: DeparturePage.new(),
		MenuColumn.Page.START: StartPage.new(),
		MenuColumn.Page.BUS: BusPage.new(),
		MenuColumn.Page.SKY: SkyPage.new(),
	}
	for page: MenuPage in _pages.values() as Array[MenuPage]:
		page.visible = false
		page.changed.connect(_show_choice)
		_drawer.add_child(page)
	column.page_requested.connect(_toggle_page)
	column.mode_chosen.connect(_choose_mode)
	column.start_requested.connect(start_drive)
	column.settings_requested.connect(_open_settings)
	add_child(_settings)
	_settings.closed.connect(func() -> void:
		_root.visible = true
		column.focus_settings())


func _open_settings() -> void:
	_root.visible = false
	_settings.open()


func _choose_mode(mode: GameSession.Mode) -> void:
	GameSession.mode = mode
	if not Atmosphere.is_time_fixed:
		Atmosphere.hours = Settings.get_float(SettingKeys.START_HOUR)
	close_page()
	_show_choice()


## Zeigt die Auswahl auf den Karten, am Bus und im Licht über dem Hof.
func _show_choice() -> void:
	var route: LineRoute = GameSession.current_start().route
	if GameSession.mode == GameSession.Mode.LINE:
		var trip: Trip = GameSession.trip()
		route = trip.route
		GameSession.departure = trip.departure
		if not Atmosphere.is_time_fixed:
			Atmosphere.hours = trip.departure / 60.0
	for index: int in _models.size():
		_models[index].visible = index == GameSession.bus
	_models[GameSession.bus].display.show_text(route.line, route.destination)
	column.refresh()


func _toggle_page(page: MenuColumn.Page) -> void:
	if page == _open_page:
		close_page()
	else:
		open_page(page)


func open_page(page: MenuColumn.Page) -> void:
	for candidate: MenuColumn.Page in _pages:
		_pages[candidate].visible = candidate == page
	_open_page = page
	_pages[page].refresh()
	column.mark(page)
	_drawer.offset_right = _drawer.offset_left + _pages[page].extent
	_drawer.offset_bottom = 0.0
	_drawer.visible = true
	_move_drawer(MenuColumn.WIDTH, 1.0)
	_pages[page].first_focus().grab_focus()


func close_page() -> void:
	if _open_page < 0:
		return
	column.cards[_open_page as MenuColumn.Page].grab_focus()
	_open_page = -1
	column.mark(-1)
	_move_drawer(MenuColumn.WIDTH - _SLIDE, 0.0)


func _move_drawer(x: float, opacity: float) -> void:
	if _slide != null:
		_slide.kill()
	elif opacity > 0.0:
		_drawer.modulate.a = 0.0
		_drawer.position.x = MenuColumn.WIDTH - _SLIDE
	_slide = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide.tween_property(_drawer, "position:x", x, _SLIDE_SECONDS)
	_slide.tween_property(_drawer, "modulate:a", opacity, _SLIDE_SECONDS)
	_slide.chain().tween_callback(func() -> void: _drawer.visible = _open_page >= 0)


func selected_bus() -> BusSpec.Id:
	return GameSession.bus


func start_drive() -> void:
	GameSession.is_driving = true
	SceneLoader.change_scene(_WORLD)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and _open_page >= 0:
		close_page()
		get_viewport().set_input_as_handled()
		return
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null:
		match button.button_index:
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
				_is_dragging = button.pressed
			MOUSE_BUTTON_WHEEL_UP:
				_zoom = maxf(_zoom * 0.93, 0.5)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom = minf(_zoom / 0.93, 1.5)
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and _is_dragging:
		_yaw -= motion.screen_relative.x * _DRAG_DEGREES_PER_PIXEL
		_pitch = clampf(_pitch + motion.screen_relative.y * _DRAG_DEGREES_PER_PIXEL, 2.0, 55.0)


## Je schmaler der freie Bereich, desto weiter weicht die Kamera zurück.
func _wanted_distance() -> float:
	const MOST: float = 1.9
	var screen: float = maxf(get_viewport().get_visible_rect().size.x, 1.0)
	var narrow: float = (screen - MenuColumn.WIDTH) / maxf(screen - _wanted_cover(), 1.0)
	return (8.0 + _models[GameSession.bus].spec.length) * _zoom * clampf(narrow, 1.0, MOST)


func _wanted_cover() -> float:
	return MenuColumn.WIDTH + (_pages[_open_page as MenuColumn.Page].extent if _open_page >= 0 else 0.0)


func _process(delta: float) -> void:
	if _pages.is_empty():
		return
	_models[GameSession.bus].show_parked(delta)
	var look: Vector2 = ControlTuning.read(InputActions.LOOK_LEFT, InputActions.LOOK_RIGHT)
	if absf(look.x + look.y) > _STICK_DEADZONE and not _settings.visible:
		_yaw += (look.x + look.y) * _STICK_DEGREES_PER_SECOND * delta
	elif not _is_dragging:
		_yaw += _TURN_DEGREES_PER_SECOND * delta
	_distance = lerpf(_distance, _wanted_distance(), 1.0 - exp(-5.0 * delta))
	_covered = lerpf(_covered, _wanted_cover(), 1.0 - exp(-7.0 * delta))
	_aim_camera()


## Kreist um den Bus; die Bildmitte rückt in den freien Bereich neben dem Menü.
func _aim_camera() -> void:
	var turn: Basis = Basis(Vector3.UP, deg_to_rad(180.0 - _yaw)) * Basis(Vector3.RIGHT, deg_to_rad(-_pitch))
	var center: Vector3 = Vector3(0.0, 0.6, 0.0)
	camera.look_at_from_position(center + turn.z * _distance, center)
	var view: Vector2 = get_viewport().get_visible_rect().size
	camera.h_offset = (
		-_covered / maxf(view.x, 1.0) * _distance * tan(deg_to_rad(camera.fov * 0.5)) * view.aspect() * 0.95
	)


func test_views() -> Array[TestView]:
	var result: Array[TestView] = []
	for key: String in BusSpec.KEYS:
		result.append(TestView.new(_BUS_VIEW + key, Vector3.ZERO, Vector3.ZERO, 205.0))
	for page: String in MenuColumn.Page.keys() as Array[String]:
		result.append(TestView.new(_PAGE_VIEW + page.to_lower(), Vector3.ZERO, Vector3.ZERO, 205.0))
	return result


func show_view(view: TestView) -> void:
	if view.id.begins_with(_PAGE_VIEW):
		var page: MenuColumn.Page = MenuColumn.Page.get(view.id.trim_prefix(_PAGE_VIEW).to_upper())
		_choose_mode(GameSession.Mode.FREE if page == MenuColumn.Page.START else GameSession.Mode.LINE)
		open_page(page)
	else:
		close_page()
		GameSession.bus = BusSpec.id_of(view.id.trim_prefix(_BUS_VIEW)) as BusSpec.Id
		_show_choice()
	_yaw = 38.0
	_distance = _wanted_distance()
	_covered = _wanted_cover()
	set_process(true)
	await get_tree().create_timer(_SLIDE_SECONDS * 1.5).timeout
