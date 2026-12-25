class_name DriveViews
extends RefCounted
## Prüfansichten rund um den stehenden Bus und die Messfahrt im Cockpit.

const _SUN: float = 215.0
const _INSIDE: PackedStringArray = ["cockpit", "look_left", "look_right", "cab", "inside", "driver"]
const _OPEN_DOORS: PackedStringArray = ["doors", "inside"]
const _LIGHTS_ON: PackedStringArray = ["front", "rear"]
## Ziel der Messfahrt in Bassenheim.
const _BENCHMARK_TARGET: Vector2 = Vector2(2548.0, -676.0)

var _drive: BusDrive
var _index: WorldIndex
var _autopilot: Autopilot


func _init(drive: BusDrive, index: WorldIndex) -> void:
	_drive = drive
	_index = index


func all() -> Array[TestView]:
	var spec: BusSpec = _drive.bus.spec
	var eye: Vector3 = spec.driver_eye()
	return [
		_view("cockpit", eye, eye + Vector3(0.1, -0.3, -1.0)),
		_view("look_left", eye, eye + Vector3(-1.0, -0.15, -0.9)),
		_view("look_right", eye, eye + Vector3(1.0, -0.1, -1.0)),
		_view("cab", eye + Vector3(0.95, 0.2, 0.8), eye + Vector3(-0.1, -0.7, -0.7)),
		_view(
			"inside", Vector3(0.1, spec.floor_height + 1.65, 2.6),
			Vector3(0.0, spec.floor_height + 1.0, spec.length * 0.75)
		),
		_view("front", Vector3(-5.0, 2.0, -6.0), Vector3(0.2, 1.4, 2.4)),
		_view("rear", Vector3(-5.5, 2.4, spec.length + 5.5), Vector3(0.0, 1.5, spec.length - 3.0)),
		_view("doors", Vector3(4.0, 1.7, -1.5), Vector3(0.8, 1.3, 2.2)),
		TestView.new("chase", Vector3.INF, Vector3.INF, _SUN),
		TestView.new("driver", Vector3.INF, Vector3.INF, _SUN),
	]


## Ansicht mit Punkten im Bus, z ab der vorderen Stoßstange.
func _view(id: String, from: Vector3, to: Vector3) -> TestView:
	var middle: Vector3 = Vector3(0.0, 0.0, _drive.bus.spec.segments[0].middle())
	return TestView.new(id, from - middle, to - middle, _SUN)


## Zeigt eine Ansicht; ohne feste Position mit der Fahrkamera, sonst mit [param free].
func show(view: TestView, free: FreeCamera) -> void:
	var bus: Bus = _drive.bus
	var is_inside: bool = view.id in _INSIDE
	for door: int in bus.spec.doors.size():
		bus.equipment.set_door(door, view.id in _OPEN_DOORS, 0.0)
	bus.equipment.is_light_automatic = Atmosphere.is_time_fixed
	bus.equipment.cabin_light = view.id == "inside"
	bus.equipment.low_beam = view.id in _LIGHTS_ON
	_drive.camera.view = BusCamera.View.DRIVER if is_inside else BusCamera.View.CHASE
	if not view.position.is_finite():
		_drive.camera.make_current()
		return
	free.set_process(false)
	free.near = 0.06
	free.fov = 72.0 if is_inside else 50.0
	var frame: Transform3D = bus.sections[0].global_transform
	free.look_at_from_position(frame * view.position, frame * view.target)
	free.make_current()


## Messfahrt: Der Autopilot folgt der Straße bis Bassenheim. Je Bild einmal aufrufen.
func drive_benchmark() -> void:
	if _autopilot == null:
		_drive.driver.is_enabled = false
		var bus: Bus = _drive.bus
		var back: Vector3 = bus.sections[0].global_basis.z
		var place: Vector3 = bus.focus()
		_autopilot = Autopilot.new(bus, RouteFinder.new(_index).find(
			Vector2(place.x, place.z), -Vector2(back.x, back.z), _BENCHMARK_TARGET
		))
	_autopilot.steer()
