class_name FreeCamera
extends Camera3D
## Frei fliegende Entwicklerkamera: rechte Maustaste halten zum Umsehen, WASD/QE
## zum Bewegen, Umschalt für schnell, Mausrad für die Grundgeschwindigkeit.

const _LOOK_DEGREES_PER_PIXEL: float = 0.12
const _MAX_PITCH: float = 89.0
const _FAST_FACTOR: float = 6.0
const _RESPONSE: float = 10.0
const _MIN_SPEED: float = 0.5
const _MAX_SPEED: float = 100.0

var _speed: float = 5.0
var _velocity: Vector3 = Vector3.ZERO


func _ready() -> void:
	# Bewegt sich pro Bild, nicht pro Physikschritt.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Graphics.profile_changed.connect(_apply_profile)
	_apply_profile(Graphics.profile)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if not current:
		return
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null:
		_handle_button(button)
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var turn: Vector2 = motion.screen_relative * _LOOK_DEGREES_PER_PIXEL
		rotation_degrees = Vector3(
			clampf(rotation_degrees.x - turn.y, -_MAX_PITCH, _MAX_PITCH),
			rotation_degrees.y - turn.x,
			0.0
		)


func _process(delta: float) -> void:
	if not current:
		return
	var direction: Vector3 = Vector3(
		Input.get_axis(InputActions.CAMERA_LEFT, InputActions.CAMERA_RIGHT),
		Input.get_axis(InputActions.CAMERA_DOWN, InputActions.CAMERA_UP),
		Input.get_axis(InputActions.CAMERA_FORWARD, InputActions.CAMERA_BACK)
	).limit_length()
	var target: Vector3 = basis * direction * _speed
	if Input.is_action_pressed(InputActions.CAMERA_FAST):
		target *= _FAST_FACTOR
	# Exponentielle Annäherung: gleiches Verhalten bei jeder Bildrate.
	_velocity = _velocity.lerp(target, 1.0 - exp(-_RESPONSE * delta))
	position += _velocity * delta


func _handle_button(button: InputEventMouseButton) -> void:
	match button.button_index:
		MOUSE_BUTTON_RIGHT:
			Input.mouse_mode = (
				Input.MOUSE_MODE_CAPTURED if button.pressed else Input.MOUSE_MODE_VISIBLE
			)
		MOUSE_BUTTON_WHEEL_UP:
			_speed = minf(_speed * 1.15, _MAX_SPEED)
		MOUSE_BUTTON_WHEEL_DOWN:
			_speed = maxf(_speed / 1.15, _MIN_SPEED)


func _apply_profile(profile: GraphicsProfile) -> void:
	far = profile.view_distance
