class_name DriveCase
extends TestCase
## Grundlage der Fahrtests: stellt einen Bus auf eine ebene oder geneigte Prüffläche.

var _ground: StaticBody3D
var _bus: Bus


func _setup(which: BusSpec.Id, slope_degrees: float = 0.0, start: float = 0.0) -> void:
	_ground = StaticBody3D.new()
	_ground.collision_layer = 2
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	_ground.add_child(shape)
	add_child(_ground)
	_ground.rotation_degrees.x = slope_degrees
	_bus = Bus.create(which)
	add_child(_bus)
	var anchors: PackedVector3Array = []
	for station: float in _bus.anchor_stations():
		anchors.append(_ground.global_basis * Vector3(0.0, 0.0, station + start))
	_bus.place(anchors)
	_bus.set_frozen(false)


func _finish() -> void:
	_bus.free()
	_ground.free()


func _seconds(duration: float) -> void:
	for _step: int in roundi(duration * 120.0):
		await get_tree().physics_frame


func _name() -> String:
	return _bus.spec.title()


## Stellt die Pedale so, dass der Bus sein Tempo hält; laufend aufrufen.
func _hold_speed(target: float) -> void:
	var error: float = target - _bus.speed
	_bus.controls.throttle = clampf(error * 0.6, 0.0, 1.0)
	_bus.controls.brake = clampf(-error * 0.3 - 0.1, 0.0, 1.0)


## Setzt den fahrenden Bus auf ein Tempo in m/s, ohne ihn erst beschleunigen zu lassen.
func _push(speed: float, gear: int = 4) -> void:
	for section: BusSection in _bus.sections:
		section.linear_velocity = -section.global_basis.z * speed
		for wheel: BusWheel in section.wheels:
			wheel.reset()
	_bus.speed = speed
	_bus.powertrain.gear = gear


## Löst die Bremse und legt den Vorwärtsgang ein.
func _get_ready() -> void:
	_bus.controls.parking_brake = false
	_bus.powertrain.selector = Powertrain.Selector.DRIVE
