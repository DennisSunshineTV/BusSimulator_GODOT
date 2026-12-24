class_name BusWheel
extends RefCounted
## Ein Rad (oder Zwillingsrad) mit Luftfeder, Dämpfer und Reifen.
##
## Der Reifen wird als Bürste mit Einlauflänge gerechnet: Die Aufstandsfläche verformt
## sich, bis die Haftgrenze erreicht ist. Dasselbe Modell trägt damit die Fahrt und hält
## den Bus am Hang still.

const TRAVEL: float = 0.13
const _BUMP_STOP: float = 0.1
const _SAMPLES: PackedFloat32Array = [-0.75, -0.4, 0.0, 0.4, 0.75]
const _FREQUENCY: float = 1.25
const _DAMPING: float = 0.32
## Schräglaufsteifigkeit je Newton Radlast und Radiant.
const _CORNERING: float = 8.5
const _RELAXATION: float = 0.55
const _ROAD_GRIP: float = 0.85
const _OFFROAD_GRIP: float = 0.5
const _ROAD_ROLLING: float = 0.007
const _OFFROAD_ROLLING: float = 0.055
const _ROAD_LAYER: int = 2

var axle: BusSpec.Axle
## Aufstandspunkt im Ruhezustand, lokal zum Wagenteil.
var mount: Vector3
var radius: float
## Lenkeinschlag nach rechts in Radiant.
var steer: float = 0.0
## Einfederung gegenüber der Normallage in Metern.
var compression: float = 0.0
var load_force: float = 0.0
var is_grounded: bool = false
var is_on_road: bool = true
## Drehwinkel und -geschwindigkeit für die Darstellung.
var spin: float = 0.0
var spin_speed: float = 0.0
## Statische Radlast, von der Niveauregelung nachgeführt.
var preload_force: float = 0.0
var nominal_load: float = 0.0
## Haftung bei Nässe und Schnee im Verhältnis zu trockenem Untergrund.
var road_grip: float = 1.0
var field_grip: float = 1.0

var _contact: Vector3
var _normal: Vector3 = Vector3.UP
var _previous_compression: float = 0.0
## Verformung der Aufstandsfläche: x quer, y längs.
var _bristle: Vector2 = Vector2.ZERO


func setup(load_newton: float) -> void:
	nominal_load = load_newton
	preload_force = load_newton


func stiffness() -> float:
	return nominal_load / 9.81 * pow(TAU * _FREQUENCY, 2.0)


func reset() -> void:
	compression = 0.0
	_previous_compression = 0.0
	_bristle = Vector2.ZERO
	preload_force = nominal_load
	spin_speed = 0.0


## Tastet den Untergrund über die Breite der Aufstandsfläche ab. Mehrere Strahlen
## lassen das Rad an Bordsteinen abrollen, statt hinaufzuspringen.
func probe(space: PhysicsDirectSpaceState3D, body: BusSection, delta: float) -> void:
	var frame: Transform3D = body.global_transform
	var forward: Vector3 = Vector3(sin(steer), 0.0, -cos(steer))
	var highest: float = -INF
	is_grounded = false
	for sample: float in _SAMPLES:
		var along: float = sample * radius
		var from: Vector3 = mount + forward * along + Vector3.UP * (radius + TRAVEL)
		var to: Vector3 = mount + forward * along + Vector3.DOWN * TRAVEL * 1.6
		body.ray.from = frame * from
		body.ray.to = frame * to
		var hit: Dictionary = space.intersect_ray(body.ray)
		if hit.is_empty():
			continue
		var place: Vector3 = hit["position"]
		# Höhe der Radnabe, bei der die Lauffläche diesen Punkt gerade berührt.
		var hub: float = (frame.affine_inverse() * place).y + sqrt(radius * radius - along * along)
		if hub <= highest:
			continue
		highest = hub
		is_grounded = true
		_normal = hit["normal"]
		var ground: CollisionObject3D = hit["collider"]
		is_on_road = ground.collision_layer & _ROAD_LAYER != 0
	_previous_compression = compression
	if not is_grounded:
		compression = move_toward(compression, -TRAVEL, delta * 1.5)
		return
	compression = clampf(highest - radius, -TRAVEL, TRAVEL)
	_contact = frame * (mount + Vector3.UP * compression)
	if _normal.dot(frame.basis.y) < 0.75:
		# Bordsteinkanten und Wände geben keine brauchbare Fahrbahnebene.
		_normal = frame.basis.y


## Aufstandspunkt auf dem Boden.
func contact() -> Vector3:
	return _contact


## Federkraft; [param roll] ist die Mehrkraft des Stabilisators.
func update_load(roll: float, delta: float) -> void:
	if not is_grounded:
		load_force = 0.0
		return
	var rate: float = clampf((compression - _previous_compression) / delta, -1.2, 1.2)
	var damping: float = 2.0 * _DAMPING * sqrt(stiffness() * nominal_load / 9.81)
	var stop: float = maxf(0.0, compression - _BUMP_STOP) * stiffness() * 12.0
	load_force = maxf(
		0.0, preload_force + stiffness() * compression + damping * rate + stop + roll
	)


func grip() -> float:
	return _ROAD_GRIP * road_grip if is_on_road else _OFFROAD_GRIP * field_grip


## Wendet Feder- und Reifenkräfte an. [param drive_force] und [param brake_force] in
## Newton am Radumfang.
func apply(body: BusSection, drive_force: float, brake_force: float, delta: float) -> void:
	if not is_grounded or load_force <= 0.0:
		_bristle = Vector2.ZERO
		_spin_freely(delta)
		return
	var frame: Basis = body.global_basis
	var heading: Vector3 = (frame * Vector3(sin(steer), 0.0, -cos(steer))).slide(_normal).normalized()
	var right: Vector3 = heading.cross(_normal)
	var velocity: Vector3 = body.velocity_at(_contact)
	var along: float = velocity.dot(heading)
	var across: float = velocity.dot(right)
	var limit: float = load_force * grip()
	var share_mass: float = load_force / 9.81

	var long_force: float = _brake(along, minf(brake_force, limit), share_mass, delta)
	long_force += drive_force
	var rolling: float = _ROAD_ROLLING if is_on_road else _OFFROAD_ROLLING
	long_force -= load_force * rolling * clampf(along * 4.0, -1.0, 1.0)
	# ABS und Antriebsschlupfregelung halten das Rad an der Haftgrenze.
	long_force = clampf(long_force, -limit * 0.96, limit * 0.96)

	var lateral_limit: float = sqrt(maxf(limit * limit - long_force * long_force, limit * limit * 0.05))
	var lateral: float = _side_force(along, across, lateral_limit, share_mass, delta)
	var force: Vector3 = _normal * load_force + heading * long_force + right * lateral
	body.apply_force(force, _contact - body.global_position)

	spin_speed = along / radius
	spin = fposmod(spin + spin_speed * delta, TAU)


## Bremskraft mit Haftung: hält nach dem Stillstand gegen das Wegrollen.
func _brake(along: float, capacity: float, share_mass: float, delta: float) -> float:
	if capacity < 1.0:
		_bristle.y = 0.0
		return 0.0
	var hardness: float = share_mass * 700.0
	_bristle.y = clampf(_bristle.y + along * delta, -capacity / hardness, capacity / hardness)
	var damping: float = share_mass * 22.0
	return clampf(-hardness * _bristle.y - damping * along, -capacity, capacity)


func _side_force(
	along: float, across: float, limit: float, share_mass: float, delta: float
) -> float:
	var hardness: float = _CORNERING * load_force / _RELAXATION
	# Einlaufverhalten: Beim Rollen erneuert sich die Aufstandsfläche ständig.
	var renewal: float = absf(along) / _RELAXATION
	_bristle.x = (_bristle.x + across * delta) / (1.0 + renewal * delta)
	var widest: float = limit * 1.6 / hardness
	_bristle.x = clampf(_bristle.x, -widest, widest)
	var demand: float = hardness * _bristle.x / limit
	var force: float = -limit * sin(1.35 * atan(demand / 1.35))
	var settle: float = share_mass * 9.0 * exp(-absf(along) * 0.6)
	return clampf(force - settle * across, -limit, limit)


func _spin_freely(delta: float) -> void:
	spin_speed *= exp(-0.4 * delta)
	spin = fposmod(spin + spin_speed * delta, TAU)
