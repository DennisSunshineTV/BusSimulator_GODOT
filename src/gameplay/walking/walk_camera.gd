class_name WalkCamera
extends Camera3D
## Blick des Fahrers zu Fuß: hinter ihm oder aus seinen Augen.

## Figur des Fahrers; seine eigenen Augen sehen ihn nicht, werfen aber seinen Schatten.
const OWN_LAYER: int = 1 << 19
const _DEGREES_PER_PIXEL: float = 0.12
const _DISTANCE: float = 3.1
const _FOV: float = 62.0
const _TURN_SPEED: Vector2 = Vector2(150.0, 90.0)

var body: WalkerBody
var is_first_person: bool = false:
	set(value):
		is_first_person = value
		set_cull_mask_value(20, not value)
## Blickrichtung in Grad; nach links und oben positiv.
var look: Vector2 = Vector2.ZERO

var _distance: float = _DISTANCE
var _height: float = 0.0
var _stick_x: AxisFilter = AxisFilter.new()
var _stick_y: AxisFilter = AxisFilter.new()


func _init() -> void:
	name = "WalkCamera"
	near = 0.05
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 10


func _ready() -> void:
	Graphics.profile_changed.connect(_apply_profile)
	_apply_profile(Graphics.profile)
	ControlTuning.apply_look(_stick_x)
	ControlTuning.apply_look(_stick_y)


func _apply_profile(profile: GraphicsProfile) -> void:
	far = profile.view_distance


## Blickt in Richtung [param yaw] (Bogenmaß) und setzt die Kamera ohne Nachlauf dorthin.
func aim(yaw: float) -> void:
	look = Vector2(rad_to_deg(yaw), -8.0)
	_height = body.global_position.y
	_distance = _DISTANCE
	_place(0.0)


func _unhandled_input(event: InputEvent) -> void:
	if not current:
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var turn: Vector2 = (
			motion.screen_relative * _DEGREES_PER_PIXEL * Settings.get_float(SettingKeys.MOUSE_SENSITIVITY)
		)
		_turn(-turn.x, -turn.y * _vertical_sign())


func _turn(across: float, upward: float) -> void:
	look.x = wrapf(look.x + across, -180.0, 180.0)
	look.y = clampf(look.y + upward, -75.0, 70.0)


static func _vertical_sign() -> float:
	return -1.0 if Settings.get_bool(SettingKeys.INVERT_LOOK) else 1.0


func _process(delta: float) -> void:
	if not current or body == null:
		return
	var across: Vector2 = ControlTuning.read(InputActions.LOOK_RIGHT, InputActions.LOOK_LEFT)
	var upward: Vector2 = ControlTuning.read(InputActions.LOOK_DOWN, InputActions.LOOK_UP)
	var stick: Vector2 = Vector2(
		_stick_x.update(across.x, across.y, delta), _stick_y.update(upward.x, upward.y, delta) * _vertical_sign()
	)
	stick *= _TURN_SPEED * Settings.get_float(SettingKeys.LOOK_SPEED) * delta
	_turn(stick.x, stick.y)
	_place(delta)


func _place(delta: float) -> void:
	var feet: Vector3 = body.get_global_transform_interpolated().origin
	# Stufen nimmt der Blick weich.
	_height = feet.y if absf(feet.y - _height) > 1.0 else lerpf(_height, feet.y, 1.0 - exp(-14.0 * delta))
	var eye: Vector3 = Vector3(feet.x, _height + WalkerBody.EYE_HEIGHT, feet.z)
	var turned: Basis = Basis(Vector3.UP, deg_to_rad(look.x)) * Basis(Vector3.RIGHT, deg_to_rad(look.y))
	if is_first_person:
		fov = Settings.get_float(SettingKeys.FIELD_OF_VIEW)
		global_transform = Transform3D(turned, eye)
		return
	fov = _FOV
	# Leicht über die rechte Schulter, damit er nicht verdeckt, worauf er zugeht.
	var pivot: Vector3 = eye + turned.x * 0.35 * smoothstep(0.6, 2.0, _distance)
	var wanted: float = _free_distance(eye, pivot + turned.z * _DISTANCE)
	# Vor einer Wand sofort heran, danach weich zurück.
	_distance = wanted if wanted < _distance else lerpf(_distance, wanted, 1.0 - exp(-5.0 * delta))
	global_transform = Transform3D(turned, pivot + turned.z * _distance)


func _free_distance(from: Vector3, to: Vector3) -> float:
	const GAP: float = 0.22
	var way: Vector3 = to - from
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		from, to + way.normalized() * GAP, body.collision_mask
	)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return _DISTANCE
	var place: Vector3 = hit["position"]
	return clampf(from.distance_to(place) - GAP, 0.35, _DISTANCE)
