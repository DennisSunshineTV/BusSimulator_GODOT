class_name MainMenu
extends GameScene
## Hauptmenü: Bus und Starthaltestelle wählen, Bus auf dem Betriebshof ansehen.

const _WORLD: String = "res://src/world/game_world.tscn"
const _PANEL_WIDTH: float = 470.0
const _TURN_DEGREES_PER_SECOND: float = 3.0
const _DRAG_DEGREES_PER_PIXEL: float = 0.25
const _STICK_DEGREES_PER_SECOND: float = 110.0
const _STICK_DEADZONE: float = 0.15

@onready var camera: Camera3D = $Camera
@onready var environment_rig: EnvironmentRig = $EnvironmentRig

var _models: Array[BusModel] = []
var _buttons: Array[Button] = []
var _values: Dictionary[String, Label] = {}
var _description: Label
var _starts: OptionButton
var _yaw: float = 38.0
var _pitch: float = 9.0
var _zoom: float = 1.0
var _distance: float = 14.0
var _is_dragging: bool = false
var _controls: ControlsMenu = ControlsMenu.new()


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
	_select(GameSession.bus)
	_buttons[GameSession.bus].grab_focus(true)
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
		model.display.show_text("350", "Koblenz Hauptbahnhof")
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
	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiStyle.theme()
	layer.add_child(root)
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.flat(Color(UiStyle.PANEL, 0.86), 0, 40.0))
	panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	panel.custom_minimum_size.x = _PANEL_WIDTH
	root.add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	column.add_child(UiStyle.label("Bus-Simulator", 42))
	column.add_child(UiStyle.label("Ochtendung – Bassenheim", 19, UiStyle.TEXT_MUTED))
	_add_gap(column, 18.0)
	column.add_child(UiStyle.label("Bus", 17, UiStyle.TEXT_MUTED))
	_add_bus_buttons(column)
	_add_gap(column, 8.0)
	_description = UiStyle.label("", 17)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.custom_minimum_size = Vector2(_PANEL_WIDTH - 80.0, 74.0)
	column.add_child(_description)
	_add_data_sheet(column)
	_add_gap(column, 12.0)
	column.add_child(UiStyle.label("Starthaltestelle", 17, UiStyle.TEXT_MUTED))
	_starts = OptionButton.new()
	for point: GameSession.StartPoint in GameSession.start_points():
		_starts.add_item(point.title())
	_starts.select(GameSession.start)
	_starts.item_selected.connect(func(index: int) -> void: GameSession.start = index)
	column.add_child(_starts)
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	var drive: Button = Button.new()
	drive.text = "Fahrt starten"
	drive.add_theme_font_size_override("font_size", 22)
	UiStyle.make_primary(drive)
	drive.pressed.connect(start_drive)
	column.add_child(drive)
	var controls: Button = Button.new()
	controls.text = "Steuerung"
	controls.pressed.connect(func() -> void:
		root.visible = false
		_controls.open())
	column.add_child(controls)
	_add_conditions(root)
	add_child(_controls)
	_controls.closed.connect(func() -> void:
		root.visible = true
		controls.grab_focus())
	var leave: Button = Button.new()
	leave.text = "Beenden"
	leave.pressed.connect(func() -> void: get_tree().quit())
	column.add_child(leave)


## Wetter und Tageszeit wirken sofort auf den Hof hinter dem Menü.
func _add_conditions(root: Control) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.flat(Color(UiStyle.PANEL, 0.86), 12, 24.0))
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 32)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var conditions: ConditionsPanel = ConditionsPanel.new()
	conditions.custom_minimum_size.x = 400.0
	panel.add_child(conditions)
	root.add_child(panel)


func _add_gap(column: VBoxContainer, height: float) -> void:
	var gap: Control = Control.new()
	gap.custom_minimum_size.y = height
	column.add_child(gap)


func _add_bus_buttons(column: VBoxContainer) -> void:
	var group: ButtonGroup = ButtonGroup.new()
	for model: BusModel in _models:
		var button: Button = Button.new()
		button.toggle_mode = true
		button.button_group = group
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text = model.spec.display_name
		var chosen: StyleBoxFlat = UiStyle.flat(Color(UiStyle.ACCENT, 0.2), 6)
		chosen.border_color = UiStyle.ACCENT
		chosen.border_width_left = 4
		chosen.content_margin_left = 18.0
		chosen.content_margin_top = 11.0
		chosen.content_margin_bottom = 11.0
		button.add_theme_stylebox_override("pressed", chosen)
		button.add_theme_stylebox_override("hover_pressed", chosen)
		var length: Label = UiStyle.label(_number(model.spec.length, 1) + " m", 17, UiStyle.TEXT_MUTED)
		length.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 18)
		length.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		button.add_child(length)
		button.pressed.connect(_select.bind(model.spec.id))
		# Mit Gamepad und Pfeiltasten wechselt der Bus schon beim Durchgehen.
		button.focus_entered.connect(_select.bind(model.spec.id))
		column.add_child(button)
		_buttons.append(button)


func _add_data_sheet(column: VBoxContainer) -> void:
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 4)
	column.add_child(grid)
	for caption: String in ["Plätze", "Türen", "Antrieb", "Leistung", "Leergewicht", "Höchsttempo"]:
		grid.add_child(UiStyle.label(caption, 16, UiStyle.TEXT_MUTED))
		var value: Label = UiStyle.label("", 16)
		grid.add_child(value)
		_values[caption] = value


## Zahl in deutscher Schreibweise.
static func _number(value: float, digits: int) -> String:
	return String.num(value, digits).pad_decimals(digits).replace(".", ",")


func _select(which: BusSpec.Id) -> void:
	GameSession.bus = which
	for index: int in _models.size():
		_models[index].visible = index == which
	_buttons[which].button_pressed = true
	var spec: BusSpec = _models[which].spec
	_description.text = spec.description
	_values["Plätze"].text = "%d Sitzplätze" % spec.seats
	if spec.standing > 0:
		_values["Plätze"].text += ", %d Stehplätze" % spec.standing
	_values["Türen"].text = str(spec.doors.size())
	_values["Antrieb"].text = spec.drive_label
	_values["Leistung"].text = "%d kW (%d PS)" % [roundi(spec.power_kw), roundi(spec.power_kw * 1.36)]
	_values["Leergewicht"].text = _number(spec.total_mass() / 1000.0, 1) + " t"
	_values["Höchsttempo"].text = "%d km/h" % roundi(spec.top_speed_kmh)


func selected_bus() -> BusSpec.Id:
	return GameSession.bus


func start_drive() -> void:
	GameSession.is_driving = true
	SceneLoader.change_scene(_WORLD)


func _unhandled_input(event: InputEvent) -> void:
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


func _wanted_distance() -> float:
	return (6.0 + _models[GameSession.bus].spec.length * 0.88) * _zoom


func _process(delta: float) -> void:
	if _models.is_empty() or null in _models or _buttons.is_empty():
		return
	_models[GameSession.bus].show_parked(delta)
	var look: Vector2 = ControlTuning.read(InputActions.LOOK_LEFT, InputActions.LOOK_RIGHT)
	if absf(look.x + look.y) > _STICK_DEADZONE and not _controls.visible:
		_yaw += (look.x + look.y) * _STICK_DEGREES_PER_SECOND * delta
	elif not _is_dragging:
		_yaw += _TURN_DEGREES_PER_SECOND * delta
	_distance = lerpf(_distance, _wanted_distance(), 1.0 - exp(-5.0 * delta))
	var turn: Basis = Basis(Vector3.UP, deg_to_rad(180.0 - _yaw)) * Basis(Vector3.RIGHT, deg_to_rad(-_pitch))
	var center: Vector3 = Vector3(0.0, 0.6, 0.0)
	camera.look_at_from_position(center + turn.z * _distance, center)
	# Die Bildmitte rückt in den freien Bereich rechts der Leiste.
	var free_share: float = _PANEL_WIDTH / maxf(get_viewport().get_visible_rect().size.x, 1.0)
	camera.h_offset = -free_share * _distance * tan(deg_to_rad(camera.fov * 0.5)) * (
		get_viewport().get_visible_rect().size.aspect() * 0.95
	)


func test_views() -> Array[TestView]:
	var result: Array[TestView] = []
	for key: String in BusSpec.KEYS:
		result.append(TestView.new("menu_" + key, Vector3.ZERO, Vector3.ZERO, 205.0))
	return result


func show_view(view: TestView) -> void:
	_select(BusSpec.id_of(view.id.trim_prefix("menu_")) as BusSpec.Id)
	_yaw = 38.0
	_distance = _wanted_distance()
	set_process(true)
	await get_tree().process_frame
