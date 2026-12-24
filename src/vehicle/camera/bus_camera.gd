class_name BusCamera
extends Camera3D
## Kamera des Fahrspiels: Fahrersicht mit Mausblick oder Verfolgersicht um den Bus.

signal view_changed

enum View { DRIVER, CHASE }

const _DEGREES_PER_PIXEL: float = 0.1
const _DRIVER_FOV: float = 68.0
const _CHASE_FOV: float = 55.0
const _OBSTACLES: int = 1 | 2 | 4
## Nach so vielen Sekunden ohne Maus folgt die Außenkamera wieder der Fahrtrichtung.
const _RECENTER_SECONDS: float = 3.0
const _REST_PITCH: float = -11.0

var bus: Bus
var view: View = View.DRIVER:
	set(value):
		view = value
		_apply_view()

## Blickrichtung in Grad; nach links und oben positiv.
var _look: Vector2 = Vector2.ZERO
var _orbit: Vector2 = Vector2(0.0, _REST_PITCH)
var _heading: float = 0.0
var _zoom: float = 1.0
var _distance: float = 12.0
var _since_input: float = INF


func _init() -> void:
	name = "BusCamera"
	near = 0.06
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Nach dem Bus aktualisieren, sonst hinkt das Bild ein Bild hinterher.
	process_priority = 10


func _ready() -> void:
	Graphics.profile_changed.connect(_apply_profile)
	_apply_profile(Graphics.profile)
	reset()


func _apply_profile(profile: GraphicsProfile) -> void:
	far = profile.view_distance


## Blick geradeaus, etwa nach dem Versetzen des Busses.
func reset() -> void:
	_look = Vector2(-2.0, -7.0)
	_orbit = Vector2(0.0, _REST_PITCH)
	_heading = _bus_heading()
	_zoom = 1.0
	_apply_view()


func toggle_view() -> void:
	view = View.CHASE if view == View.DRIVER else View.DRIVER


func _apply_view() -> void:
	fov = _DRIVER_FOV if view == View.DRIVER else _CHASE_FOV
	_zoom = 1.0
	if bus != null and bus.model != null:
		bus.model.is_cockpit_visible = view == View.DRIVER
	view_changed.emit()


func _bus_heading() -> float:
	var back: Vector3 = bus.sections[0].get_global_transform_interpolated().basis.z
	return rad_to_deg(atan2(back.x, back.z))


func _unhandled_input(event: InputEvent) -> void:
	if not current:
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var turn: Vector2 = motion.screen_relative * _DEGREES_PER_PIXEL
		if view == View.DRIVER:
			_look.x = clampf(_look.x - turn.x, -140.0, 140.0)
			_look.y = clampf(_look.y - turn.y, -65.0, 45.0)
		else:
			_orbit.x = wrapf(_orbit.x - turn.x * 1.6, -180.0, 180.0)
			_orbit.y = clampf(_orbit.y - turn.y * 1.2, -70.0, 8.0)
			_since_input = 0.0
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button == null or not button.pressed:
		return
	match button.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			_zoom = maxf(_zoom * 0.92, 0.45)
		MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = minf(_zoom / 0.92, 1.25 if view == View.DRIVER else 2.4)
		MOUSE_BUTTON_MIDDLE:
			reset()


func _process(delta: float) -> void:
	if not current or bus == null:
		return
	if view == View.DRIVER:
		_update_driver()
	else:
		_update_chase(delta)


func _update_driver() -> void:
	var body: Transform3D = bus.sections[0].get_global_transform_interpolated()
	var eye: Vector3 = bus.spec.driver_eye()
	eye.z -= bus.spec.segments[0].middle()
	# Beim Blick zur Seite wandert der Kopf mit.
	var turned: float = deg_to_rad(_look.x)
	eye += Vector3(-sin(turned) * 0.09, 0.0, -0.05 * (cos(turned) - 1.0))
	var look: Basis = Basis(Vector3.UP, turned) * Basis(Vector3.RIGHT, deg_to_rad(_look.y))
	global_transform = body * Transform3D(look, eye)
	fov = _DRIVER_FOV * _zoom


func _update_chase(delta: float) -> void:
	_since_input += delta
	_heading = lerp_angle(
		deg_to_rad(_heading), deg_to_rad(_bus_heading()), 1.0 - exp(-2.4 * delta)
	) * 180.0 / PI
	if _since_input > _RECENTER_SECONDS and bus.speed_kmh() > 8.0:
		_orbit = _orbit.lerp(Vector2(0.0, _REST_PITCH), 1.0 - exp(-1.2 * delta))
	var length: float = bus.spec.length
	var body: Transform3D = bus.sections[0].get_global_transform_interpolated()
	# Bei langen Zügen liegt die Bildmitte weiter hinten.
	var pivot: Vector3 = body.origin + Vector3.UP * 2.3 + body.basis.z * (length - 12.0) * 0.12
	var direction: Vector3 = (
		Basis(Vector3.UP, deg_to_rad(_heading + _orbit.x)) * Basis(Vector3.RIGHT, deg_to_rad(_orbit.y))
	).z
	var wanted: float = (7.5 + length * 0.62) * _zoom
	_distance = lerpf(_distance, _free_distance(pivot, direction, wanted), 1.0 - exp(-8.0 * delta))
	look_at_from_position(pivot + direction * _distance, pivot)


## Entfernung, bis zu der nichts zwischen Bus und Kamera steht.
func _free_distance(pivot: Vector3, direction: Vector3, wanted: float) -> float:
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		pivot, pivot + direction * (wanted + 0.4), _OBSTACLES
	)
	var hit: Dictionary = bus.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return wanted
	var place: Vector3 = hit["position"]
	return maxf(3.0, pivot.distance_to(place) - 0.4)
