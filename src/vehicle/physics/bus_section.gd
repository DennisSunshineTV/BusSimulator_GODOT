class_name BusSection
extends RigidBody3D
## Starrer Wagenteil eines Busses mit seinen Achsen. Der lokale Ursprung liegt auf
## Fahrbahnhöhe in der Mitte des Wagenkastens, vorn ist -Z.

const VEHICLE_LAYER: int = 8
const _GROUND_MASK: int = 1 | 2
const _OBSTACLE_MASK: int = 1 | 2 | 4 | 8
const _CLEARANCE: float = 0.34
## Zusätzliche Wanksteifigkeit des Stabilisators im Verhältnis zur Luftfeder.
const _ROLL_BAR: float = 0.9
## Zeitkonstante der Niveauregelung in Sekunden.
const _LEVEL_SECONDS: float = 2.2

var segment: BusSpec.Segment
var wheels: Array[BusWheel] = []
var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
## Absenkung der Türseite in Metern.
var kneel: float = 0.0

var _inertia_per_mass: Vector3
## Schwung, mit dem es nach dem Festhalten weitergeht.
var _held_velocity: Vector3
var _held_spin: Vector3


func setup(spec: BusSpec, index: int) -> void:
	segment = spec.segments[index]
	name = "Section%d" % index
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, spec.center_height, local_z(segment.center_station))
	var length: float = segment.back - segment.front
	_inertia_per_mass = Vector3(
		length * length + spec.height * spec.height, length * length + BusSpec.WIDTH * BusSpec.WIDTH,
		BusSpec.WIDTH * BusSpec.WIDTH + spec.height * spec.height * 0.6
	) / 12.0
	set_payload(0.0)
	can_sleep = false
	collision_layer = VEHICLE_LAYER
	collision_mask = _OBSTACLE_MASK
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.35
	freeze = true
	_add_shape(spec, length)
	for axle: BusSpec.Axle in segment.axles:
		for side: float in [-1.0, 1.0] as Array[float]:
			var wheel: BusWheel = BusWheel.new()
			wheel.axle = axle
			wheel.radius = spec.wheel_radius
			wheel.mount = Vector3(side * spec.track * 0.5, 0.0, local_z(axle.station))
			wheels.append(wheel)
	ray.collision_mask = _GROUND_MASK
	ray.exclude = [get_rid()]


func hold() -> void:
	if freeze:
		return
	_held_velocity = linear_velocity
	_held_spin = angular_velocity
	freeze = true


func release() -> void:
	if not freeze:
		return
	freeze = false
	linear_velocity = _held_velocity
	angular_velocity = _held_spin


func stop() -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_held_velocity = Vector3.ZERO
	_held_spin = Vector3.ZERO


## Zuladung in kg.
func set_payload(kilograms: float) -> void:
	mass = segment.mass + kilograms
	inertia = _inertia_per_mass * mass


func local_z(station: float) -> float:
	return station - segment.middle()


func _add_shape(spec: BusSpec, length: float) -> void:
	# Abgeschrägte Unterkante, damit Bordsteine und Kuppen nicht hängen bleiben.
	var half: float = BusSpec.WIDTH * 0.5
	var points: PackedVector3Array = []
	for z: float in [-length * 0.5, length * 0.5] as Array[float]:
		for x: float in [-half, half] as Array[float]:
			points.append(Vector3(x * 0.8, _CLEARANCE, z * 0.93))
			points.append(Vector3(x, _CLEARANCE + 0.22, z))
			points.append(Vector3(x * 0.92, spec.height, z))
	var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	shape.points = points
	var node: CollisionShape3D = CollisionShape3D.new()
	node.shape = shape
	add_child(node)


## Verteilt die Gewichtskraft auf die Achsen. [param carried] ist die Stützlast des
## nachfolgenden Wagenteils am hinteren Drehpunkt; Rückgabe: Stützlast vorn.
func distribute_load(carried: float, carried_station: float) -> float:
	var weight: float = mass * 9.81
	var total: float = weight + carried
	var center: float = (
		(weight * segment.center_station + carried * carried_station) / total
	)
	var front_support: float = segment.joint_station
	var first_axle: int = 0
	if front_support < 0.0:
		front_support = segment.axles[0].station
		first_axle = 1
	var rear_station: float = 0.0
	var rear_count: int = segment.axles.size() - first_axle
	for index: int in range(first_axle, segment.axles.size()):
		rear_station += segment.axles[index].station / rear_count
	var rear_load: float = total * (center - front_support) / (rear_station - front_support)
	var front_load: float = total - rear_load
	for index: int in wheels.size():
		var axle_index: int = floori(index * 0.5)
		wheels[index].nominal_load = (
			(front_load if axle_index < first_axle else rear_load / rear_count) * 0.5
		)
	return front_load if first_axle == 0 else 0.0


func velocity_at(place: Vector3) -> Vector3:
	return linear_velocity + angular_velocity.cross(place - global_transform * center_of_mass)


## Steigung der Fahrbahn unter den Achsen (Sinus). Das Einnicken des Aufbaus zählt nicht mit.
func road_grade() -> float:
	var front: Vector3 = wheels[0].contact() + wheels[1].contact()
	var rear: Vector3 = wheels[-2].contact() + wheels[-1].contact()
	return (front - rear).normalized().y


func update_suspension(delta: float) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for wheel: BusWheel in wheels:
		wheel.probe(space, self, delta)
	for index: int in range(0, wheels.size(), 2):
		var left: BusWheel = wheels[index]
		var right: BusWheel = wheels[index + 1]
		_regulate_level(left, right, delta)
		var roll: float = (right.compression - left.compression - kneel) * left.stiffness() * _ROLL_BAR
		left.update_load(-roll * 0.5, delta)
		right.update_load(roll * 0.5, delta)


## Luftfederung: gleicht Beladung aus und senkt beim Kneeling die Türseite ab.
func _regulate_level(left: BusWheel, right: BusWheel, delta: float) -> void:
	if not left.is_grounded or not right.is_grounded:
		return
	var error: float = (left.compression + right.compression) * 0.5 - kneel * 0.5
	var step: float = error * left.stiffness() * delta / _LEVEL_SECONDS
	var middle: float = (left.preload_force + right.preload_force) * 0.5 + step
	middle = clampf(middle, left.nominal_load * 0.4, left.nominal_load * 1.8)
	var tilt: float = kneel * 0.5 * left.stiffness()
	left.preload_force = middle + tilt
	right.preload_force = middle - tilt
