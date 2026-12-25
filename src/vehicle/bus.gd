class_name Bus
extends Node3D
## Fahrbarer Bus: verbindet Wagenteile, Antrieb, Lenkung und Bremsen.
##
## Der Bus liest nur [member controls]; woher die Bedienung kommt, ist ihm egal.

const _BRAKE_DECELERATION: float = 6.5
const _BRAKE_LAG_SECONDS: float = 0.18
const _PARKING_DECELERATION: float = 4.6
const _STOP_DECELERATION: float = 2.6
## Weiter knicken die Gelenke nicht; bei diesem Winkel berühren sich die inneren Wagenecken.
const MAX_JOINT_YAW: float = deg_to_rad(54.0)
const _MAX_JOINT_PITCH: float = deg_to_rad(9.0)
## Der Knickschutz bremst beim Zurücksetzen so, dass der Bus bei diesem Winkel steht. Unterhalb des
## zweiten gibt er wieder frei.
const _FOLD_LIMIT: float = deg_to_rad(50.0)
const _FOLD_RELEASE: float = deg_to_rad(46.0)
const _FOLD_DECELERATION: float = 4.5
const _MAX_JOINT_ROLL: float = deg_to_rad(6.0)
## Knickschutz: Dämpfungsmoment je Winkelgeschwindigkeit im Gelenk.
const _JOINT_DAMPING: float = 65000.0
## Verdrehen sich die Wagenteile längs gegeneinander, geben Rahmen und Drehkranz federnd nach.
const _TWIST_STIFFNESS: float = 1200000.0
const _TWIST_DAMPING: float = 45000.0
const _DRAG_AREA: float = 4.6
const _AIR_DENSITY: float = 1.2

var spec: BusSpec
var controls: BusControls = BusControls.new()
var equipment: BusEquipment
## Sichtbares Modell; ohne Modell läuft nur die Physik.
var model: BusModel
var powertrain: Powertrain
var steering: BusSteering
var sections: Array[BusSection] = []
## Geschwindigkeit des Vorderwagens in Fahrtrichtung, m/s.
var speed: float = 0.0
var odometer: float = 0.0
## Haltestellenbremse: hält den Bus und sperrt das Fahrpedal, etwa bei offenen Türen.
var is_held_at_stop: bool = false
var brake_pressure: float = 0.0

var _joints: Array[Generic6DOFJoint3D] = []
var _payload: PackedFloat32Array = []
var _is_folded: bool = false


static func create(which: BusSpec.Id) -> Bus:
	var bus: Bus = Bus.new()
	bus.name = "Bus"
	bus.spec = BusSpec.create(which)
	bus.powertrain = Powertrain.new(bus.spec)
	bus.steering = BusSteering.new(bus.spec)
	bus.equipment = BusEquipment.new(bus.spec)
	return bus


func _ready() -> void:
	for index: int in spec.segments.size():
		var section: BusSection = BusSection.new()
		section.setup(spec, index)
		add_child(section)
		sections.append(section)
	for section: BusSection in sections:
		for other: BusSection in sections:
			if other != section:
				section.add_collision_exception_with(other)
	_distribute_loads()
	for section: BusSection in sections:
		for wheel: BusWheel in section.wheels:
			wheel.reset()


## Hängt das sichtbare Modell an die Wagenteile. Der Bus muss im Baum sein.
func attach_model(p_model: BusModel) -> void:
	model = p_model
	add_child(model)
	for index: int in sections.size():
		model.bodies[index].reparent(sections[index], false)
		model.bodies[index].transform = Transform3D.IDENTITY


func _process(delta: float) -> void:
	if model != null:
		model.show_state(self, delta)


## Gewicht der Fahrgäste je Wagenteil in kg. Mit der Last werden die Luftfedern steifer und heben
## den Bus wieder auf sein Niveau.
func set_payload(kilograms: PackedFloat32Array) -> void:
	if kilograms == _payload:
		return
	_payload = kilograms
	powertrain.mass = 0.0
	for index: int in sections.size():
		sections[index].set_payload(kilograms[index])
		powertrain.mass += sections[index].mass
	_distribute_loads()


func _distribute_loads() -> void:
	var carried: float = 0.0
	var station: float = 0.0
	for index: int in range(sections.size() - 1, -1, -1):
		carried = sections[index].distribute_load(carried, station)
		station = spec.segments[index].joint_station


## Stationen der Stützpunkte, durch die [method place] den Bus legt: Vorderachse,
## Gelenke, letzte Achse.
func anchor_stations() -> PackedFloat32Array:
	var result: PackedFloat32Array = [spec.segments[0].axles[0].station]
	for index: int in range(1, spec.segments.size()):
		result.append(spec.segments[index].joint_station)
	result.append(spec.segments[-1].axles[-1].station)
	return result


## Stellt den Bus mit den Stützpunkten auf die angegebenen Fahrbahnpunkte. Die Abstände
## werden dabei auf die wahren Maße gebracht. Danach steht er eingefroren.
func place(anchors: PackedVector3Array) -> void:
	set_frozen(true)
	_remove_joints()
	_create_joints()
	var stations: PackedFloat32Array = anchor_stations()
	var node: Vector3 = anchors[0]
	for index: int in sections.size():
		var backward: Vector3 = (anchors[index + 1] - node).normalized()
		var right: Vector3 = Vector3.UP.cross(backward).normalized()
		var frame: Basis = Basis(right, backward.cross(right), backward)
		var section: BusSection = sections[index]
		section.global_transform = Transform3D(
			frame, node + backward * (section.segment.middle() - stations[index])
		)
		section.stop()
		section.reset_physics_interpolation()
		for wheel: BusWheel in section.wheels:
			wheel.reset()
		node += backward * (stations[index + 1] - stations[index])
	steering.reset()
	equipment.reset()
	speed = 0.0
	brake_pressure = 1.0


## Hält den Bus fest. Losgelassen fährt er mit dem Tempo weiter, das er vorher hatte.
func set_frozen(frozen: bool) -> void:
	for section: BusSection in sections:
		if frozen:
			section.hold()
		else:
			section.release()
	set_physics_process(not frozen)


## Haftung von Fahrbahn und Gelände gegenüber trockenem Untergrund.
func set_grip(road: float, field: float) -> void:
	steering.grip = road
	for section: BusSection in sections:
		for wheel: BusWheel in section.wheels:
			wheel.road_grip = road
			wheel.field_grip = field


func is_frozen() -> bool:
	return sections[0].freeze


## Mitte des Vorderwagens.
func focus() -> Vector3:
	return sections[0].global_position


## Knickwinkel am Gelenk vor Wagenteil [param index]; rechts positiv.
func joint_angle(index: int) -> float:
	var relative: Basis = sections[index - 1].global_basis.inverse() * sections[index].global_basis
	return atan2(-relative.z.x, relative.z.z)


func _widest_fold() -> float:
	var widest: float = 0.0
	for index: int in range(1, sections.size()):
		widest = maxf(widest, absf(joint_angle(index)))
	return widest


func speed_kmh() -> float:
	return absf(speed) * 3.6


func _physics_process(delta: float) -> void:
	var front: BusSection = sections[0]
	var heading: Vector3 = -front.global_basis.z
	speed = front.linear_velocity.dot(heading)
	odometer += absf(speed) * delta
	equipment.update(delta, speed_kmh(), steering.angle)
	is_held_at_stop = controls.stop_brake or not equipment.are_doors_closed()
	for section: BusSection in sections:
		section.kneel = equipment.kneel * spec.kneeling
	steering.fold = _widest_fold()
	steering.update(controls.steering, speed, delta)
	_steer_wheels()
	for section: BusSection in sections:
		section.update_suspension(delta)

	var brake_target: float = clampf(controls.brake, 0.0, 1.0)
	brake_pressure = lerpf(brake_pressure, brake_target, 1.0 - exp(-delta / _BRAKE_LAG_SECONDS))
	if brake_target == 0.0 and brake_pressure < 0.01:
		brake_pressure = 0.0
	_watch_folding()
	var is_held: bool = is_held_at_stop or controls.parking_brake or brake_pressure > 0.05 or _is_folded
	var throttle: float = 0.0 if is_held else clampf(controls.throttle, 0.0, 1.0)
	var torque: float = powertrain.update(
		throttle, speed / spec.wheel_radius, front.road_grade(), is_held, delta
	)
	_apply_wheel_forces(torque / spec.wheel_radius, delta)
	_apply_drag(heading)
	_work_joints()


## Beim Zurücksetzen knickt ein Gelenkbus immer weiter ein, bis nur noch Vorwärtsfahren hilft.
func _watch_folding() -> void:
	if powertrain.selector != Powertrain.Selector.REVERSE:
		_is_folded = false
		return
	var now: float = 0.0
	var at_rest: float = 0.0
	for index: int in range(1, sections.size()):
		var angle: float = joint_angle(index)
		var rate: Vector3 = sections[index].angular_velocity - sections[index - 1].angular_velocity
		var growth: float = maxf(-rate.dot(sections[index - 1].global_basis.y) * signf(angle), 0.0)
		now = maxf(now, absf(angle))
		# Beim Bremsen knickt der Bus erst noch schneller ein, daher mehr als der halbe Weg.
		at_rest = maxf(at_rest, absf(angle) + growth * absf(speed) / _FOLD_DECELERATION * 0.75)
	if _is_folded:
		_is_folded = now > _FOLD_RELEASE or absf(speed) > 0.1
	elif at_rest > _FOLD_LIMIT:
		_is_folded = true
		equipment.notice.emit("Knickwinkel zu groß: Vorwärtsgang wählen")


func _steer_wheels() -> void:
	for index: int in sections.size():
		for wheel: BusWheel in sections[index].wheels:
			if wheel.axle.steered:
				wheel.steer = steering.angle_for(wheel.axle, wheel.mount.x, speed)
			elif wheel.axle.follow_ratio != 0.0:
				wheel.steer = joint_angle(index) * wheel.axle.follow_ratio


func _apply_wheel_forces(drive_force: float, delta: float) -> void:
	var driven_load: float = 0.0
	for section: BusSection in sections:
		for wheel: BusWheel in section.wheels:
			if wheel.axle.driven:
				driven_load += wheel.load_force
	for section: BusSection in sections:
		for wheel: BusWheel in section.wheels:
			var drive: float = 0.0
			if wheel.axle.driven and driven_load > 0.0:
				drive = drive_force * wheel.load_force / driven_load
			var deceleration: float = brake_pressure * _BRAKE_DECELERATION
			if is_held_at_stop:
				deceleration = maxf(deceleration, _STOP_DECELERATION)
			if _is_folded:
				deceleration = maxf(deceleration, _FOLD_DECELERATION)
			if controls.parking_brake and not wheel.axle.steered:
				deceleration = maxf(deceleration, _PARKING_DECELERATION)
			wheel.apply(section, drive, wheel.load_force * deceleration / 9.81, delta)


func _apply_drag(heading: Vector3) -> void:
	sections[0].apply_central_force(
		-heading * 0.5 * _AIR_DENSITY * _DRAG_AREA * speed * absf(speed)
	)


## Momente zwischen den Wagenteilen: Dämpfung des Knickens und Federung des Verdrehens.
func _work_joints() -> void:
	for index: int in range(1, sections.size()):
		var front: BusSection = sections[index - 1]
		var rear: BusSection = sections[index]
		var up: Vector3 = front.global_basis.y
		var rate: Vector3 = rear.angular_velocity - front.angular_velocity
		# Schneller Fahrt entspricht stärkere Dämpfung, wie bei der Gelenksteuerung.
		var bend: Vector3 = up * rate.dot(up) * _JOINT_DAMPING * (1.0 + absf(speed) * 0.12)
		var along: Vector3 = (front.global_basis.z + rear.global_basis.z).normalized()
		var twist: float = rear.global_basis.y.cross(up).dot(along)
		var torque: Vector3 = along * (twist * _TWIST_STIFFNESS - rate.dot(along) * _TWIST_DAMPING) - bend
		rear.apply_torque(torque)
		front.apply_torque(-torque)


## Verbindet die Wagenteile. Die Gelenkwinkel zählen ab der Lage in diesem Augenblick, deshalb
## werden sie dafür gerade hintereinandergestellt.
func _create_joints() -> void:
	for index: int in range(1, sections.size()):
		var front: BusSection = sections[index - 1]
		var joint: Generic6DOFJoint3D = Generic6DOFJoint3D.new()
		add_child(joint)
		var station: float = spec.segments[index].joint_station
		sections[index].global_transform = front.global_transform.translated_local(
			Vector3(0.0, 0.0, front.local_z(station) - sections[index].local_z(station))
		)
		joint.global_transform = front.global_transform * Transform3D(
			Basis.IDENTITY, Vector3(0.0, spec.wheel_radius, front.local_z(station))
		)
		for flag: Generic6DOFJoint3D.Param in [
			Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT
		] as Array[Generic6DOFJoint3D.Param]:
			joint.set_param_x(flag, 0.0)
			joint.set_param_y(flag, 0.0)
			joint.set_param_z(flag, 0.0)
		joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -_MAX_JOINT_PITCH)
		joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, _MAX_JOINT_PITCH)
		joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -MAX_JOINT_YAW)
		joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, MAX_JOINT_YAW)
		joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -_MAX_JOINT_ROLL)
		joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, _MAX_JOINT_ROLL)
		joint.node_a = joint.get_path_to(front)
		joint.node_b = joint.get_path_to(sections[index])
		_joints.append(joint)


func _remove_joints() -> void:
	for joint: Generic6DOFJoint3D in _joints:
		joint.free()
	_joints.clear()
