class_name BusDrive
extends Node3D
## Fahrt mit einem Bus: Modell, Kollision der Umgebung, Kamera, Bedienung und Anzeigen.

signal menu_requested

const _COLLISION_RADIUS: float = 90.0
const _RESET_REACH: float = 60.0
## Unter das Gelände gefallen oder umgekippt.
const _LOST_DEPTH: float = 12.0
const _STANDING_KMH: float = 1.0

var bus: Bus
var camera: BusCamera = BusCamera.new()
var driver: BusDriver = BusDriver.new()
var hud: DrivingHud = DrivingHud.new()
var pause_menu: PauseMenu = PauseMenu.new()
var report_screen: ReportScreen = ReportScreen.new()
var mirror_environment: Environment
## Dienst nach Fahrplan oder [code]null[/code] bei freier Fahrt.
var duty: LineDuty

var _world: WorldData
var _index: WorldIndex
var _collision: WorldStreamer = WorldStreamer.new()
var _is_waiting: bool = true
var _autopilot: Autopilot
## Auswertung, die erscheint, sobald der Bus steht.
var _report: TripReport


## Baut den Bus auf und stellt ihn an die Starthaltestelle.
func prepare(
	world: WorldData, index: WorldIndex, plots: PlotIndex, materials: WorldMaterials
) -> void:
	name = "BusDrive"
	_world = world
	_index = index
	bus = Bus.create(GameSession.bus)
	add_child(bus)
	bus.attach_model(BusModel.create(await _draft(GameSession.bus)))
	bus.model.add_spray()
	if GameSession.mode == GameSession.Mode.LINE:
		duty = LineDuty.create(bus, world, index)
		duty.notice.connect(hud.show_notice)
		duty.finished.connect(_on_trip_finished)
		duty.begin(GameSession.trip())
		_show_destination(duty.trip.route.line, duty.trip.route.destination)
	else:
		_show_start_destination()
	bus.place(_start_anchors())
	if duty != null:
		add_child(duty)

	var layers: Array[TileLayer] = [
		CollisionLayer.new(world, index, plots, materials, _COLLISION_RADIUS),
	]
	_collision.name = "CollisionStreamer"
	_collision.setup(world.bounds(), layers)
	_collision.follow = bus.focus
	add_child(_collision)
	_collision.update_focus(bus.focus())

	Graphics.profile_changed.connect(_apply_profile)
	_apply_profile(Graphics.profile)
	camera.bus = bus
	add_child(camera)
	camera.make_current()
	driver.bus = bus
	add_child(driver)
	hud.setup(bus, index, duty)
	add_child(hud)
	add_child(pause_menu)
	pause_menu.resumed.connect(_capture_mouse.bind(true))
	pause_menu.reset_requested.connect(reset_bus)
	pause_menu.restart_requested.connect(func() -> void: begin_trip(duty.trip))
	pause_menu.menu_requested.connect(menu_requested.emit)
	add_child(report_screen)
	report_screen.trip_requested.connect(begin_trip)
	report_screen.free_drive_requested.connect(end_duty)
	report_screen.menu_requested.connect(menu_requested.emit)
	Bindings.gamepad_lost.connect(_on_gamepad_lost)


func _apply_profile(profile: GraphicsProfile) -> void:
	for mirror: BusMirror in bus.model.mirrors:
		mirror.configure(profile.mirror_height, mirror_environment)


func _draft(which: BusSpec.Id) -> BusModel.Blueprint:
	var result: Array[BusModel.Blueprint] = []
	Jobs.submit(
		BusModel.draft.bind(which),
		func(sheet: BusModel.Blueprint) -> void: result.append(sheet)
	)
	while result.is_empty():
		await get_tree().process_frame
	return result[0]


func _show_destination(line: String, destination: String) -> void:
	bus.equipment.show_route(line, destination)
	if bus.model != null:
		bus.model.display.show_text(line, destination)


func _show_start_destination() -> void:
	var route: LineRoute = GameSession.current_start().route
	_show_destination(route.line, route.destination)


## Aufstellung an der ersten Haltestelle der Fahrt oder am gewählten Startpunkt.
func _start_anchors() -> PackedVector3Array:
	var stop: BusStop = (
		duty.first_stop() if duty != null else _world.bus_stops[GameSession.current_start().stop.number]
	)
	return BusPlacement.anchors_at_stop(_index, bus.anchor_stations(), stop)


## Prüfansichten rund um den stehenden Bus; Positionen relativ zum Vorderwagen.
func test_views() -> Array[TestView]:
	var length: float = bus.spec.length
	var eye: Vector3 = bus.spec.driver_eye()
	return [
		_test_view("cockpit", eye, eye + Vector3(0.1, -0.3, -1.0)),
		_test_view("look_left", eye, eye + Vector3(-1.0, -0.15, -0.9)),
		_test_view("look_right", eye, eye + Vector3(1.0, -0.1, -1.0)),
		_test_view("cab", eye + Vector3(0.95, 0.2, 0.8), eye + Vector3(-0.1, -0.7, -0.7)),
		_test_view(
			"inside", Vector3(0.1, bus.spec.floor_height + 1.65, 2.6),
			Vector3(0.0, bus.spec.floor_height + 1.0, length * 0.75)
		),
		_test_view("front", Vector3(-5.0, 2.0, -6.0), Vector3(0.2, 1.4, 2.4)),
		_test_view("rear", Vector3(-5.5, 2.4, length + 5.5), Vector3(0.0, 1.5, length - 3.0)),
		_test_view("doors", Vector3(4.0, 1.7, -1.5), Vector3(0.8, 1.3, 2.2)),
		TestView.new("chase", Vector3.INF, Vector3.INF, 215.0),
		TestView.new("driver", Vector3.INF, Vector3.INF, 215.0),
	]


func _test_view(id: String, from: Vector3, to: Vector3) -> TestView:
	var middle: Vector3 = Vector3(0.0, 0.0, bus.spec.segments[0].middle())
	return TestView.new(id, from - middle, to - middle, 215.0)


func show_view(view: TestView, free: FreeCamera) -> void:
	var is_inside: bool = view.id in ["cockpit", "look_left", "look_right", "cab", "inside", "driver"]
	var is_open: bool = view.id in ["doors", "inside"]
	for door: int in bus.spec.doors.size():
		bus.equipment.set_door(door, is_open, 0.0)
	bus.equipment.is_light_automatic = Atmosphere.is_time_fixed
	bus.equipment.cabin_light = view.id == "inside"
	bus.equipment.low_beam = view.id in ["front", "rear"]
	camera.view = BusCamera.View.DRIVER if is_inside else BusCamera.View.CHASE
	if not view.position.is_finite():
		camera.make_current()
		return
	free.set_process(false)
	free.near = 0.06
	free.fov = 72.0 if is_inside else 50.0
	var frame: Transform3D = bus.sections[0].global_transform
	free.look_at_from_position(frame * view.position, frame * view.target)
	free.make_current()


## Messfahrt im Cockpit: Der Autopilot folgt der Linie bis zur Endhaltestelle.
func drive_benchmark() -> void:
	const TARGET: Vector2 = Vector2(2548.0, -676.0)
	if _autopilot == null:
		driver.is_enabled = false
		var heading: Vector3 = -bus.sections[0].global_basis.z
		var place: Vector3 = bus.focus()
		_autopilot = Autopilot.new(bus, RouteFinder.new(_index).find(
			Vector2(place.x, place.z), Vector2(heading.x, heading.z), TARGET
		))
	_autopilot.steer()


func is_ready_to_drive() -> bool:
	return _collision.is_idle() and not _is_waiting and (duty == null or duty.is_ready())


func progress() -> float:
	return _collision.progress()


func begin() -> void:
	if not LaunchOptions.current().is_automated():
		_capture_mouse(true)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _capture_mouse(captured: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


func _physics_process(_delta: float) -> void:
	bus.set_grip(Atmosphere.ground.grip(), Atmosphere.ground.field_grip())
	bus.equipment.follow_daylight(Atmosphere.needs_headlights(), Atmosphere.is_dark())
	# Erst losfahren, wenn rundum fester Boden geladen ist.
	if _is_waiting:
		if _collision.is_idle() and _are_shapes_complete():
			_is_waiting = false
			bus.set_frozen(false)
		return
	if _report != null and bus.speed_kmh() < _STANDING_KMH:
		_show_report()
	var place: Vector3 = bus.focus()
	var ground: float = _world.height_at(Vector2(place.x, place.z))
	if place.y < ground - _LOST_DEPTH or bus.sections[0].global_basis.y.y < 0.2:
		reset_bus()


func _are_shapes_complete() -> bool:
	for tile: Node in _collision.get_children():
		if tile is CollisionTile and not (tile as CollisionTile).pending.is_empty():
			return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if InputActions.is_triggered(event, InputActions.PAUSE):
		_pause()
		get_viewport().set_input_as_handled()
	elif InputActions.is_triggered(event, InputActions.SWITCH_VIEW) and camera.current:
		camera.toggle_view()
	elif InputActions.is_triggered(event, InputActions.RESET_BUS):
		reset_bus()


func _pause() -> void:
	_capture_mouse(false)
	pause_menu.open(duty)


## Ohne Gamepad soll der Bus nicht führerlos weiterfahren.
func _on_gamepad_lost() -> void:
	if driver.is_enabled and not pause_menu.visible:
		hud.show_notice("Gamepad getrennt")
		_pause()


## Wechselt zwischen Fahrkamera und freier Entwicklerkamera.
func set_free_camera(free: FreeCamera, enabled: bool) -> void:
	driver.is_enabled = not enabled
	hud.visible = not enabled
	if enabled:
		free.global_transform = camera.global_transform
		free.make_current()
		_capture_mouse(false)
	else:
		camera.make_current()
		_capture_mouse(true)


## Stellt den Bus auf die nächste Straße, möglichst in seiner Fahrtrichtung.
func reset_bus() -> void:
	var back: Vector3 = bus.sections[0].global_basis.z
	var travel: Vector2 = -Vector2(back.x, back.z)
	if travel.length() < 0.1:
		travel = Vector2.UP
	var focus: Vector3 = bus.focus()
	var axle: Vector2 = Vector2(focus.x, focus.z) + travel.normalized() * 3.0
	var anchors: PackedVector3Array = BusPlacement.anchors_at(
		_index, bus.anchor_stations(), axle, travel.normalized(), _RESET_REACH
	)
	if anchors.is_empty():
		anchors = _start_anchors()
	_move_to(anchors)
	hud.show_notice("Bus auf die Straße gestellt")


## Versetzt den Bus an den gewählten Startpunkt der freien Fahrt.
func move_to_start() -> void:
	_show_start_destination()
	_move_to(_start_anchors())


## Beginnt eine andere Fahrt nach Fahrplan an ihrer ersten Haltestelle.
func begin_trip(trip: Trip) -> void:
	duty.begin(trip)
	_show_destination(trip.route.line, trip.route.destination)
	_move_to(_start_anchors())
	_take_over()


## Beendet den Dienst; der Fahrer fährt ohne Fahrplan und Fahrgäste weiter.
func end_duty() -> void:
	duty.queue_free()
	duty = null
	hud.show_duty(null)
	_show_destination("", "Dienstfahrt")
	_take_over()


func _on_trip_finished(report: TripReport) -> void:
	_report = report
	if bus.speed_kmh() > _STANDING_KMH:
		hud.show_notice("Fahrt beendet, bitte anhalten")


## Der Bus bleibt stehen, während der Spieler die Auswertung liest.
func _show_report() -> void:
	report_screen.open(_report)
	_report = null
	driver.is_enabled = false
	bus.controls.parking_brake = true
	hud.visible = false
	_capture_mouse(false)


func _take_over() -> void:
	driver.is_enabled = true
	hud.visible = true
	if not LaunchOptions.current().is_automated():
		_capture_mouse(true)


func _move_to(anchors: PackedVector3Array) -> void:
	bus.place(anchors)
	bus.controls.parking_brake = true
	bus.powertrain.selector = Powertrain.Selector.NEUTRAL
	_collision.update_focus(bus.focus())
	_is_waiting = true
	camera.reset()
