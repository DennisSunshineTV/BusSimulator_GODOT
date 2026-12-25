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
## Ab diesem Höhenunterschied zweier Strahlen liegt eine Kante dazwischen; sie wird durch Halbieren
## auf gut zwei Zentimeter genau gesucht.
const _EDGE_HEIGHT: float = 0.035
const _EDGE_STEPS: int = 3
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
## Kraft der Luftfeder in Normallage, von der Niveauregelung nachgeführt.
var preload_force: float = 0.0
## Radlast des stehenden Busses mit seinen Fahrgästen.
var nominal_load: float = 0.0
## Haftung bei Nässe und Schnee im Verhältnis zu trockenem Untergrund.
var road_grip: float = 1.0
var field_grip: float = 1.0

var _contact: Vector3
## Zwischenwerte beim Abtasten.
var _frame: Transform3D
var _to_body: Transform3D
var _highest: float = -INF
var _hit: Dictionary = {}
var _normal: Vector3 = Vector3.UP
var _previous_compression: float = 0.0
## Verformung der Aufstandsfläche: x quer, y längs.
var _bristle: Vector2 = Vector2.ZERO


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
	_frame = body.global_transform
	_to_body = _frame.affine_inverse()
	_highest = -INF
	is_grounded = false
	var last: float = NAN
	for index: int in _SAMPLES.size():
		var along: float = _SAMPLES[index] * radius
		var ground: float = _ground_at(space, body, along)
		_touch(ground, along)
		# Der Vergleich mit NAN ist immer falsch: Ohne Boden gibt es keine Kante.
		if absf(ground - last) > _EDGE_HEIGHT:
			_touch_edge(space, body, _SAMPLES[index - 1] * radius, last, along, ground)
		last = ground
	_previous_compression = compression
	if not is_grounded:
		compression = move_toward(compression, -TRAVEL, delta * 1.5)
		return
	compression = clampf(_highest - radius, -TRAVEL, TRAVEL)
	_contact = _frame * (mount + Vector3.UP * compression)
	if _normal.dot(_frame.basis.y) < 0.75:
		# Bordsteinkanten und Wände geben keine brauchbare Fahrbahnebene.
		_normal = _frame.basis.y


## Höhe des Bodens über der Standebene im Abstand [param along] vor der Radmitte; NAN ohne Boden.
func _ground_at(space: PhysicsDirectSpaceState3D, body: BusSection, along: float) -> float:
	var foot: Vector3 = mount + Vector3(sin(steer), 0.0, -cos(steer)) * along
	body.ray.from = _frame * (foot + Vector3.UP * (radius + TRAVEL))
	body.ray.to = _frame * (foot + Vector3.DOWN * TRAVEL * 1.6)
	_hit = space.intersect_ray(body.ray)
	if _hit.is_empty():
		return NAN
	var place: Vector3 = _hit["position"]
	return (_to_body * place).y


## Merkt sich den Punkt, falls die Lauffläche ihn vor allen anderen berührt.
func _touch(ground: float, along: float) -> void:
	# Höhe der Radnabe, bei der die Lauffläche den Punkt gerade berührt.
	var hub: float = ground + sqrt(radius * radius - along * along)
	if is_nan(hub) or hub <= _highest:
		return
	_highest = hub
	is_grounded = true
	_normal = _hit["normal"]
	var collider: CollisionObject3D = _hit["collider"]
	is_on_road = collider.collision_layer & _ROAD_LAYER != 0


## Sucht zwischen zwei Strahlen die Kante, über die das Rad gerade rollt.
func _touch_edge(
	space: PhysicsDirectSpaceState3D, body: BusSection, first: float, first_ground: float, second: float,
	second_ground: float
) -> void:
	var is_first_higher: bool = first_ground > second_ground
	var high: float = first if is_first_higher else second
	var low: float = second if is_first_higher else first
	if absf(high) < absf(low):
		# Die obere Fläche liegt näher an der Radmitte und trägt das Rad schon.
		return
	var middle_ground: float = (first_ground + second_ground) * 0.5
	for _step: int in _EDGE_STEPS:
		var between: float = (high + low) * 0.5
		var ground: float = _ground_at(space, body, between)
		if ground > middle_ground:
			high = between
			_touch(ground, between)
		else:
			low = between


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
