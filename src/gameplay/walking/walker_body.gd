class_name WalkerBody
extends CharacterBody3D
## Körper des Fahrers zu Fuß: geht, läuft und steigt Bordsteine und Treppen hinauf.

const HEIGHT: float = 1.78
const EYE_HEIGHT: float = 1.66
const RADIUS: float = 0.27
## Gelände, Fahrbahnen, Bauwerke und Fahrzeuge.
const _OUTSIDE_MASK: int = 1 | 2 | 4 | 8
## In einem Geschäft gelten statt Gelände und Außenwänden dessen Boden und Wände.
const _INSIDE_MASK: int = RoomCollision.LAYER | 8
const _WALK_SPEED: float = 1.9
const _RUN_SPEED: float = 4.4
const _ACCELERATION: float = 11.0
const _GRAVITY: float = 9.81
const _STEP_HEIGHT: float = 0.34
const _PROBE: float = 0.14

## Gewünschte Richtung in der Ebene, Länge 0 bis 1.
var wish: Vector2 = Vector2.ZERO
var is_running: bool = false


func _init() -> void:
	name = "WalkerBody"
	collision_layer = 1 << 4
	set_indoors(false)
	floor_snap_length = 0.38
	floor_max_angle = deg_to_rad(50.0)
	# Auf einem anfahrenden Bus rutscht er weg, statt mitgetragen zu werden.
	platform_floor_layers = 0
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = RADIUS
	capsule.height = HEIGHT
	shape.shape = capsule
	shape.position.y = HEIGHT * 0.5
	add_child(shape)


func set_indoors(is_indoors: bool) -> void:
	collision_mask = _INSIDE_MASK if is_indoors else _OUTSIDE_MASK | RoomCollision.LAYER


## Stellt ihn ohne Zwischenbild an einen anderen Ort.
func place(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	reset_physics_interpolation()


func pace() -> float:
	return Vector2(velocity.x, velocity.z).length()


func _physics_process(delta: float) -> void:
	var wanted: Vector2 = wish.limit_length(1.0) * (_RUN_SPEED if is_running else _WALK_SPEED)
	var flat: Vector2 = Vector2(velocity.x, velocity.z).move_toward(wanted, _ACCELERATION * delta)
	velocity.x = flat.x
	velocity.z = flat.y
	velocity.y = 0.0 if is_on_floor() else velocity.y - _GRAVITY * delta
	if is_on_floor() and flat.length() > 0.1:
		_climb(Vector3(flat.x, 0.0, flat.y).normalized() * _PROBE)
	move_and_slide()


## Hebt ihn auf eine Stufe, wenn vorn nur unten etwas im Weg ist.
func _climb(ahead: Vector3) -> void:
	if not test_move(global_transform, ahead):
		return
	var raised: Transform3D = global_transform.translated(Vector3.UP * _STEP_HEIGHT)
	if test_move(global_transform, Vector3.UP * _STEP_HEIGHT) or test_move(raised, ahead):
		return
	var landing: KinematicCollision3D = KinematicCollision3D.new()
	if not test_move(raised.translated(ahead), Vector3.DOWN * _STEP_HEIGHT, landing):
		return
	var flattest: float = cos(floor_max_angle)
	var rise: float = _STEP_HEIGHT + landing.get_travel().y
	if rise > 0.01 and landing.get_normal().y > flattest:
		global_position.y += rise
