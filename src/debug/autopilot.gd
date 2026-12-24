class_name Autopilot
extends RefCounted
## Fährt einen Bus entlang einer Linie, für Fahrtests und Leistungsmessungen.

const _LATERAL: float = 1.6
const _DECELERATION: float = 0.9
const _WINDOW: int = 8

var bus: Bus
var path: PackedVector3Array
var target_speed: float = 13.0
## Größter Abstand der Vorderachse von der Linie.
var worst_offset: float = 0.0
var worst_place: Vector3
var progress: int = 0


func _init(p_bus: Bus, p_path: PackedVector3Array) -> void:
	bus = p_bus
	path = p_path
	bus.powertrain.selector = Powertrain.Selector.DRIVE
	bus.controls.parking_brake = false


func is_finished() -> bool:
	return progress >= path.size() - 4


## Einmal je Zehntelsekunde aufrufen.
func steer() -> void:
	var body: Transform3D = bus.sections[0].global_transform
	var axle: Vector3 = body * Vector3(
		0.0, 0.0, bus.spec.segments[0].axles[0].station - bus.spec.segments[0].middle()
	)
	progress = _nearest(axle)
	var place: Vector2 = Vector2(axle.x, axle.z)
	var offset: float = INF
	for index: int in range(maxi(progress - 1, 0), mini(progress + 1, path.size() - 1)):
		offset = minf(offset, place.distance_to(Geometry2D.get_closest_point_to_segment(
			place, Vector2(path[index].x, path[index].z), Vector2(path[index + 1].x, path[index + 1].z)
		)))
	if offset > worst_offset:
		worst_offset = offset
		worst_place = axle
	var reach: float = 4.5 + bus.speed * 0.55
	var goal: Vector3 = _ahead(reach)
	var local: Vector3 = body.basis.inverse() * (goal - axle)
	var angle: float = atan(
		2.0 * bus.spec.steering_base() * local.x / maxf(local.length_squared(), 1.0)
	)
	bus.controls.steering = clampf(angle / maxf(bus.steering.limit_at(bus.speed), 0.01), -1.0, 1.0)
	var error: float = _safe_speed() - bus.speed
	bus.controls.throttle = clampf(error * 0.6, 0.0, 1.0)
	bus.controls.brake = clampf(-error * 0.3 - 0.05, 0.0, 1.0)


## Nächster Punkt voraus. Der Blick über mehrere Meter überspringt kurze Rücksprünge der Linie
## an Kreuzungen.
func _nearest(axle: Vector3) -> int:
	var result: int = progress
	for index: int in range(progress + 1, mini(progress + _WINDOW, path.size())):
		if axle.distance_squared_to(path[index]) <= axle.distance_squared_to(path[result]):
			result = index
	return result


func _ahead(reach: float) -> Vector3:
	var left: float = reach
	for index: int in range(progress, path.size() - 1):
		var step: float = path[index].distance_to(path[index + 1])
		if step >= left:
			return path[index].lerp(path[index + 1], left / maxf(step, 0.001))
		left -= step
	return path[-1]


## Tempo, mit dem sich jede Kurve in Sicht noch bequem anbremsen lässt.
func _safe_speed() -> float:
	var result: float = target_speed
	var distance: float = 0.0
	for index: int in range(maxi(progress, 4), path.size() - 4):
		distance += path[index].distance_to(path[index + 1])
		if distance > 110.0:
			break
		var before: Vector3 = path[index] - path[index - 4]
		var after: Vector3 = path[index + 4] - path[index]
		var bend: float = Vector2(before.x, before.z).angle_to(Vector2(after.x, after.z))
		var curvature: float = absf(bend) / maxf((before.length() + after.length()) * 0.5, 0.5)
		var corner: float = sqrt(_LATERAL / maxf(curvature, 0.001))
		result = minf(result, sqrt(corner * corner + 2.0 * _DECELERATION * maxf(0.0, distance - 4.0)))
	return maxf(result, 1.8)
