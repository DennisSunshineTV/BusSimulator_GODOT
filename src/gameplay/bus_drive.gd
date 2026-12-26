class_name BusDrive
extends Node3D
## Fahrt mit einem Bus: Modell, Kollision der Umgebung, Kamera, Bedienung und Anzeigen.

signal menu_requested

const _COLLISION_RADIUS: float = 90.0
## So viele Sekunden vor dem Bus liegt die Mitte dieses Umkreises.
const _LOOK_AHEAD: float = 1.5
## Fehlt der Boden so nah am Vorderwagen, wartet der Bus, bis er im größeren Umkreis steht.
const _FIRM_REACH: float = 16.0
const _FIRM_START: float = 45.0
const _RESET_REACH: float = 60.0
const _CLOSURE_GAP: float = 4.0
## Unter das Gelände gefallen oder umgekippt.
const _LOST_DEPTH: float = 12.0
const _STANDING_KMH: float = 1.0
## Entfernt sich der Fahrer zu Fuß weiter vom Bus, ruht der, denn die Kollision folgt dem Menschen.
const _PARKING_REACH: float = 45.0

var bus: Bus
var camera: BusCamera = BusCamera.new()
var driver: BusDriver = BusDriver.new()
var hud: DrivingHud = DrivingHud.new()
var pause_menu: PauseMenu = PauseMenu.new()
var report_screen: ReportScreen = ReportScreen.new()
var mirror_environment: Environment
## Der Fahrer zu Fuß.
var outing: DriverOuting
## Dienst nach Fahrplan oder [code]null[/code] bei freier Fahrt.
var duty: LineDuty

var _world: WorldData
var _index: WorldIndex
var _collision: WorldStreamer = WorldStreamer.new()
var _border: BorderWatch
var _is_waiting: bool = true
## Der Spieler hat übernommen; vorher läuft noch der Ladebildschirm.
var _has_begun: bool = false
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
	outing = DriverOuting.create(bus, InteriorStage.create(world, index))
	outing.notice.connect(_show_notice)
	outing.changed.connect(_on_outing_changed)
	add_child(outing)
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
	add_child(BusSounds.create(bus))

	var layers: Array[TileLayer] = [
		CollisionLayer.new(world, index, plots, materials, _COLLISION_RADIUS),
	]
	_collision.name = "CollisionStreamer"
	_collision.setup(world.bounds(), layers)
	_collision.follow = _ground_focus
	add_child(_collision)
	_collision.update_focus(bus.focus())
	var walls: WorldBorder = WorldBorder.create(world.bounds())
	add_child(walls)
	_border = BorderWatch.create(world, walls)
	_border.notice.connect(hud.show_notice)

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


## Klänge für den gewählten Bus samt Ansagen und Fahrgästen.
static func needed_sounds() -> Array[StringName]:
	return BusSounds.needed(BusSpec.create(GameSession.bus)) + Announcer.SOUNDS + CabinSounds.SOUNDS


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
		bus.model.show_route(line, destination)


func _show_start_destination() -> void:
	var route: LineRoute = GameSession.current_start().route
	_show_destination(route.line, route.destination)


## Aufstellung an der ersten Haltestelle der Fahrt oder am gewählten Startpunkt.
func _start_anchors() -> PackedVector3Array:
	var route: LineRoute = duty.trip.route if duty != null else GameSession.current_start().route
	var stop: LineStop = route.stops[0] if duty != null else GameSession.current_start().stop
	return BusPlacement.anchors_at_stop(_index, bus.anchor_stations(), route, stop, bus.spec.doors[0].station)


func is_ready_to_drive() -> bool:
	return _collision.is_idle() and not _is_waiting and (duty == null or duty.is_ready())


## Ob der Boden rund um den Bus oder den Fahrer zu Fuß geladen ist.
func is_ground_firm() -> bool:
	var place: Vector3 = outing.place()
	return _collision.is_complete(Vector2(place.x, place.z), _FIRM_REACH)


func progress() -> float:
	return _collision.progress()


## Übergibt an den Spieler. Hat er beim Laden das Fenster gewechselt, wartet die Fahrt auf ihn.
func begin() -> void:
	_has_begun = true
	if get_window().has_focus():
		_capture_mouse(true)
	else:
		_pause_unattended()


func _exit_tree() -> void:
	_capture_mouse(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_pause_unattended()


## Ohne Fahrer soll der Bus nicht weiterfahren. Automatische Läufe brauchen kein Fenster im Vordergrund.
func _pause_unattended() -> void:
	var is_attended: bool = pause_menu.visible or not (driver.is_enabled or outing.is_out)
	if _has_begun and not is_attended and not LaunchOptions.current().is_automated():
		_pause()


func _capture_mouse(captured: bool) -> void:
	var is_wanted: bool = captured and not LaunchOptions.current().is_automated()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if is_wanted else Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	bus.set_grip(Atmosphere.ground.grip(), Atmosphere.ground.field_grip())
	bus.equipment.follow_daylight(Atmosphere.needs_headlights(), Atmosphere.is_dark())
	if outing.is_out:
		_rest_while_walking()
		return
	var place: Vector3 = bus.focus()
	# Erst losfahren, wenn rundum fester Boden geladen ist. Im Stand stört kein Ruckler mehr, also wird
	# alles Fertige sofort eingehängt.
	if _is_waiting:
		for tile: Node in _collision.get_children():
			(tile as CollisionTile).flush()
		if _collision.is_idle() and _collision.is_complete(Vector2(place.x, place.z), _FIRM_START):
			_is_waiting = false
			bus.set_frozen(false)
		return
	# Auf langsamen Rechnern kann der Bus schneller sein als das Nachladen.
	if not _collision.is_complete(Vector2(place.x, place.z), _FIRM_REACH):
		_wait_for_ground()
		hud.show_notice("Die Strecke wird geladen")
		return
	if _report != null and bus.speed_kmh() < _STANDING_KMH:
		_show_report()
	var ahead: Vector3 = -bus.sections[0].global_basis.z
	_border.update(delta, Vector2(place.x, place.z), Vector2(ahead.x, ahead.z))
	var ground: float = _world.height_at(Vector2(place.x, place.z))
	if place.y < ground - _LOST_DEPTH or bus.sections[0].global_basis.y.y < 0.2:
		reset_bus()


func _ground_focus() -> Vector3:
	if outing.is_out:
		return outing.place()
	return bus.focus() + bus.sections[0].linear_velocity * _LOOK_AHEAD


func _show_notice(text: String) -> void:
	if outing.is_out:
		outing.hud.show_notice(text)
	else:
		hud.show_notice(text)


## Solange der Fahrer zu Fuß in der Nähe ist, arbeitet der Bus weiter; Fahrgäste steigen ein und aus.
func _rest_while_walking() -> void:
	# Ohne geladenen Boden fiele er durch die Welt.
	outing.body.set_physics_process(is_ground_firm())
	var focus: Vector3 = bus.focus()
	var is_far: bool = outing.distance_to_bus() > _PARKING_REACH
	if is_far or bus.is_frozen():
		var is_firm: bool = _collision.is_complete(Vector2(focus.x, focus.z), _FIRM_REACH)
		bus.set_frozen(is_far or not is_firm)


func _on_outing_changed(is_out: bool) -> void:
	driver.is_enabled = not is_out
	hud.visible = not is_out
	if not is_out:
		camera.make_current()
		_wait_for_ground()


func _wait_for_ground() -> void:
	bus.set_frozen(true)
	_collision.update_focus(bus.focus())
	_is_waiting = true


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if InputActions.is_triggered(event, InputActions.PAUSE):
		_pause()
		get_viewport().set_input_as_handled()
	elif InputActions.is_triggered(event, InputActions.LEAVE_BUS):
		if driver.is_enabled or outing.is_out:
			outing.toggle()
	elif InputActions.is_triggered(event, InputActions.SWITCH_VIEW) and camera.current:
		camera.toggle_view()
	elif InputActions.is_triggered(event, InputActions.RESET_BUS) and not outing.is_out:
		reset_bus()


func _pause() -> void:
	_capture_mouse(false)
	pause_menu.open(duty)


## Ohne Gamepad soll der Bus nicht führerlos weiterfahren.
func _on_gamepad_lost() -> void:
	if (driver.is_enabled or outing.is_out) and not pause_menu.visible:
		_show_notice("Gamepad getrennt")
		_pause()


## Wechselt zwischen Fahrkamera und freier Entwicklerkamera.
func set_free_camera(free: FreeCamera, enabled: bool) -> void:
	driver.is_enabled = not enabled and not outing.is_out
	hud.visible = driver.is_enabled
	var own: Camera3D = camera
	if outing.is_out:
		own = outing.camera
	if enabled:
		free.global_transform = own.global_transform
		free.make_current()
		_capture_mouse(false)
	else:
		own.make_current()
		_capture_mouse(true)


## Stellt den Bus auf die nächste Straße, möglichst in seiner Fahrtrichtung.
func reset_bus() -> void:
	var back: Vector3 = bus.sections[0].global_basis.z
	var travel: Vector2 = -Vector2(back.x, back.z)
	if travel.length() < 0.1:
		travel = Vector2.UP
	var axle: Vector3 = bus.focus() + 3.0 * Vector3(travel.x, 0.0, travel.y).normalized()
	var closure: WorldPoint = _border.closure_before(Vector2(axle.x, axle.z))
	if closure != null:
		travel = closure.facing
		axle = closure.position
		axle += Vector3(travel.x, 0.0, travel.y) * (bus.spec.length + _CLOSURE_GAP)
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
	outing.return_to_seat()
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
	_capture_mouse(true)


func _move_to(anchors: PackedVector3Array) -> void:
	outing.return_to_seat()
	bus.place(anchors)
	bus.controls.parking_brake = true
	bus.powertrain.selector = Powertrain.Selector.NEUTRAL
	_wait_for_ground()
	camera.reset()
