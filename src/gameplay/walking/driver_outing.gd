class_name DriverOuting
extends Node3D
## Der Fahrer verlässt den Bus, geht zu Fuß und steigt wieder ein.

## Ausgestiegen oder wieder eingestiegen.
signal changed(is_out: bool)
signal notice(text: String)

const _STANDING_KMH: float = 0.6
const _BOARDING_REACH: float = 2.6
## So weit neben der Bordwand steht er nach dem Aussteigen.
const _BESIDE: float = 0.75
const _STEP: float = 0.72
const _TURN_RATE: float = 11.0
## Eigene Ebene der Figur zusätzlich zur Welt, siehe [WalkCamera].
const _LAYERS: int = WalkCamera.OWN_LAYER

var is_out: bool = false
var body: WalkerBody
var camera: WalkCamera = WalkCamera.new()
var hud: WalkHud = WalkHud.new()
var interiors: InteriorStage

var _bus: Bus
var _figure: Person
var _is_busy: bool = false
var _has_opened_door: bool = false
var _yaw: float = 0.0
var _stride: float = 0.0
var _steps: SoundSource
var _steps_inside: SoundSource


static func create(bus: Bus, p_interiors: InteriorStage) -> DriverOuting:
	var outing: DriverOuting = DriverOuting.new()
	outing.name = "DriverOuting"
	outing._bus = bus
	outing.interiors = p_interiors
	outing.add_child(p_interiors)
	p_interiors.entered.connect(func(room: Interior) -> void: outing.hud.show_notice(room.plan.building.sign_text()))
	outing.add_child(outing.camera)
	outing.add_child(outing.hud)
	DriverFigure.order(outing._on_figure_ready)
	return outing


func _on_figure_ready(model: PersonModel) -> void:
	_figure = Person.create(model)
	for part: MeshInstance3D in _figure.find_children("*", "MeshInstance3D", true, false) as Array[Node]:
		part.layers = _LAYERS
	_figure.visible = is_out
	add_child(_figure)


func place() -> Vector3:
	return body.global_position if is_out else _bus.focus()


## Steigt aus oder ein, je nachdem, wo der Fahrer gerade ist.
func toggle() -> void:
	if _is_busy:
		return
	if is_out:
		if not is_near_bus():
			notice.emit("Zum Einsteigen näher an den Bus gehen")
			return
	elif _bus.speed_kmh() > _STANDING_KMH:
		notice.emit("Zum Aussteigen erst anhalten")
		return
	_is_busy = true
	hud.cover(func() -> void:
		_is_busy = false
		if is_out:
			return_to_seat()
		else:
			_leave())


func _leave() -> void:
	var spot: Vector3 = _find_exit()
	if spot == Vector3.INF:
		notice.emit("Neben dem Bus ist kein Platz zum Aussteigen")
		return
	_bus.controls.parking_brake = true
	_has_opened_door = _bus.equipment.door_wanted[0] == false
	_bus.equipment.set_door(0, true, 0.0)
	body = WalkerBody.new()
	add_child(body)
	body.place(spot)
	is_out = true
	var away: Vector3 = _bus.sections[0].global_basis.x
	_yaw = atan2(-away.x, -away.z)
	camera.body = body
	camera.aim(_yaw)
	camera.make_current()
	if _figure != null:
		_figure.visible = true
	hud.show_outside(true)
	changed.emit(true)


## Setzt den Fahrer sofort wieder ans Steuer.
func return_to_seat() -> void:
	if not is_out:
		return
	is_out = false
	interiors.clear()
	body.queue_free()
	body = null
	if _figure != null:
		_figure.visible = false
	if _has_opened_door:
		_bus.equipment.set_door(0, false, 0.0)
	hud.show_outside(false)
	changed.emit(false)


## Freier Platz neben der vorderen Tür, sonst neben den übrigen Türen oder dem Fahrerfenster.
func _find_exit() -> Vector3:
	var side: float = BusSpec.WIDTH * 0.5 + _BESIDE
	for door: BusSpec.Door in _bus.spec.doors:
		var spot: Vector3 = _ground_at(door.station, side)
		if spot != Vector3.INF:
			return spot
	return _ground_at(_bus.spec.driver_eye().z, -side)


func _ground_at(station: float, side: float) -> Vector3:
	const REACH: float = 2.6
	var section: BusSection = _bus.sections[_bus.spec.segment_of(station)]
	var from: Vector3 = section.global_transform * Vector3(side, 1.4, section.local_z(station))
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var hit: Dictionary = space.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * REACH, 1 | 2 | 4)
	)
	if hit.is_empty():
		return Vector3.INF
	var spot: Vector3 = hit["position"]
	var room: CapsuleShape3D = CapsuleShape3D.new()
	room.radius = WalkerBody.RADIUS
	room.height = 1.3
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = room
	query.transform.origin = spot + Vector3.UP * 1.1
	query.collision_mask = 4 | 8
	return spot + Vector3.UP * 0.02 if space.intersect_shape(query, 1).is_empty() else Vector3.INF


func is_near_bus() -> bool:
	return distance_to_bus() < _BOARDING_REACH


## Abstand zur nächsten Bordwand.
func distance_to_bus() -> float:
	var nearest: float = INF
	for section: BusSection in _bus.sections:
		var local: Vector3 = section.global_transform.affine_inverse() * place()
		var half: Vector2 = Vector2(BusSpec.WIDTH, section.segment.back - section.segment.front) * 0.5
		var beyond: Vector2 = (Vector2(local.x, local.z).abs() - half).max(Vector2.ZERO)
		nearest = minf(nearest, beyond.length())
	return nearest


func _unhandled_input(event: InputEvent) -> void:
	if is_out and camera.current and InputActions.is_triggered(event, InputActions.SWITCH_VIEW):
		camera.is_first_person = not camera.is_first_person
		get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	if not is_out:
		return
	body.set_indoors(interiors.takes_over(body.global_position))
	var across: Vector2 = ControlTuning.read(InputActions.WALK_LEFT, InputActions.WALK_RIGHT)
	var along: Vector2 = ControlTuning.read(InputActions.WALK_BACK, InputActions.WALK_FORWARD)
	var wish: Vector2 = Vector2(across.x + across.y, along.x + along.y)
	if not camera.current or _is_busy:
		wish = Vector2.ZERO
	var turned: Basis = Basis(Vector3.UP, deg_to_rad(camera.look.x))
	var way: Vector3 = turned * Vector3(wish.x, 0.0, -wish.y)
	body.wish = Vector2(way.x, way.z)
	body.is_running = Input.is_action_pressed(InputActions.WALK_FAST)


func _process(delta: float) -> void:
	if not is_out:
		return
	hud.set_near_bus(is_near_bus())
	interiors.follow(delta, body.global_position)
	_make_steps(delta)
	if _figure == null:
		return
	var pace: float = body.pace()
	if pace > 0.25:
		_yaw = lerp_angle(_yaw, atan2(-body.velocity.x, -body.velocity.z), 1.0 - exp(-_TURN_RATE * delta))
		var clips: PersonClips = _figure.model.clips
		_figure.play(PersonClips.WALK, 0.2, pace / clips.walk_speed)
	else:
		if camera.is_first_person:
			_yaw = lerp_angle(_yaw, deg_to_rad(camera.look.x), 1.0 - exp(-4.0 * delta))
		_figure.play(PersonClips.IDLE, 0.25)
	_figure.global_transform = Transform3D(
		Basis(Vector3.UP, _yaw), body.get_global_transform_interpolated().origin
	)
	_figure.animate(delta, 0.0, true)


func _make_steps(delta: float) -> void:
	if _steps == null:
		_steps = SoundSource.create(self, Vector3.ZERO, SoundLibrary.STEP_OUTSIDE, SoundMixer.NATURE_OUTSIDE, 2.0)
	var pace: float = body.pace()
	_stride += pace * delta
	if pace < 0.3 or _stride < _STEP * lerpf(1.0, 1.6, clampf((pace - 2.0) / 2.4, 0.0, 1.0)):
		return
	_stride = 0.0
	var source: SoundSource = _steps
	if interiors.is_inside:
		if _steps_inside == null:
			_steps_inside = SoundSource.create(self, Vector3.ZERO, SoundLibrary.STEP_INSIDE, SoundMixer.ROOMS, 2.0)
		source = _steps_inside
	source.global_position = body.global_position
	source.strike(randf_range(0.2, 0.3) * (1.5 if pace > 3.0 else 1.0), randf_range(0.9, 1.12))
