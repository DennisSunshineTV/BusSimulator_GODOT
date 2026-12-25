class_name Autopilot
extends RefCounted
## Fährt einen Bus entlang einer Linie, für Fahrtests und Leistungsmessungen.

const _LATERAL: float = 1.6
## In sehr engen Kurven geht es so langsam, dass die Lenkung mitkommt: Tempo je Meter Radius.
const _TIGHT: float = 0.24
const _DECELERATION: float = 0.9
const _WINDOW: int = 8
## Vorschau, mit der die Lenkung ihrer Trägheit vorgreift: Strecke und Zeit.
const _PREVIEW: float = 0.4
const _PREVIEW_SECONDS: float = 0.32
## Wie kräftig ein seitlicher Versatz ausgeglichen wird und wie schräg es dabei höchstens zurückgeht.
## Steiler aufeinander zu lenkte ein langer Bus jedes Mal über die Linie hinaus.
const _PULL: float = 1.3
const _MOST_PULL: float = deg_to_rad(13.0)
## Zwischen diesen Geschwindigkeiten (m/s) verliert sich die Rücksicht auf die eigene Drehung.
const _SLOW: float = 3.5
const _BRISK: float = 8.0
## Ab diesem Versatz fährt er langsam, bis er wieder auf der Linie ist.
const _ASTRAY: float = 0.9
const _ASTRAY_SPEED: float = 3.0
## Sanfter Fuß: größte Pedalwege und wie schnell sie sich je Aufruf ändern.
const _MOST_THROTTLE: float = 0.8
const _PEDAL_STEP: float = 0.12
## Bremspedal je Steigung (Sinus), das den Hangabtrieb aufwiegt.
const _SLOPE_BRAKE: float = 1.6
## Näher am Haltepunkt bleibt der Bus stehen.
const _AT_STOP: float = 0.25
const _LOOK_AHEAD: float = 260.0

var bus: Bus
var path: PackedVector3Array
var target_speed: float = 13.0
## Strecke bis zu einem Haltepunkt; dort bleibt der Bus stehen.
var stop_distance: float = INF
## Größter Abstand der Vorderachse von der Linie.
var worst_offset: float = 0.0
var worst_place: Vector3
var progress: int = 0


func _init(p_bus: Bus, p_path: PackedVector3Array) -> void:
	bus = p_bus
	path = p_path
	bus.powertrain.selector = Powertrain.Selector.DRIVE
	bus.controls.parking_brake = false


## Einmal je Zehntelsekunde aufrufen. Lenkt so, dass die Vorderachse auf der Linie läuft: Räder in
## Richtung der Linie, dazu ein Anteil gegen den seitlichen Versatz.
func steer() -> void:
	var body: Transform3D = bus.sections[0].global_transform
	var axle: Vector3 = body * Vector3(
		0.0, 0.0, bus.spec.segments[0].axles[0].station - bus.spec.segments[0].middle()
	)
	progress = _nearest(axle)
	var closest: Vector3 = _closest(axle)
	var away: Vector2 = Vector2(closest.x - axle.x, closest.z - axle.z)
	if away.length() > worst_offset:
		worst_offset = away.length()
		worst_place = axle
	var heading: Vector2 = Vector2(-body.basis.z.x, -body.basis.z.z).normalized()
	var offset: float = away.dot(Vector2(-heading.y, heading.x))
	var reach: float = _PREVIEW + bus.speed * _PREVIEW_SECONDS
	# Bis zu der Stelle in der Vorschau dreht sich auch der Bus weiter. Ohne das schnitte er enge Kurven;
	# bei höherem Tempo hebt es sich mit dem Schräglauf der Reifen auf.
	var turned: float = sin(bus.steering.angle) / bus.spec.steering_base() * reach
	turned *= 1.0 - smoothstep(_SLOW, _BRISK, bus.speed)
	var angle: float = heading.rotated(turned).angle_to(_direction(closest, reach))
	angle += clampf(atan(_PULL * offset / (bus.speed + 1.5)), -_MOST_PULL, _MOST_PULL)
	bus.controls.steering = clampf(angle / maxf(bus.steering.limit_at(bus.speed), 0.01), -1.0, 1.0)
	var wanted: float = minf(_safe_speed(), _speed_to_stop())
	if absf(offset) > _ASTRAY:
		wanted = minf(wanted, _ASTRAY_SPEED)
	var error: float = wanted - bus.speed
	var throttle: float = clampf(error * 0.5, 0.0, _MOST_THROTTLE)
	# Was der Hang schiebt, bremst er mit weg.
	var push: float = maxf(-bus.sections[0].road_grade(), 0.0) * _SLOPE_BRAKE
	var brake: float = clampf(-error * 0.3 - 0.05 + push, 0.0, 1.0) if error < 0.0 else 0.0
	if stop_distance <= _AT_STOP:
		# Zuletzt nur noch so fest, dass der Bus auch am Hang hält.
		throttle = 0.0
		brake = maxf(brake, 0.12 + push)
	bus.controls.throttle = (
		move_toward(bus.controls.throttle, throttle, _PEDAL_STEP) if throttle > 0.0 else 0.0
	)
	bus.controls.brake = move_toward(bus.controls.brake, brake, _PEDAL_STEP)


## Nächste Stelle auf der Linie rund um den nächsten Punkt.
func _closest(axle: Vector3) -> Vector3:
	var place: Vector2 = Vector2(axle.x, axle.z)
	var best: float = INF
	var result: Vector3 = path[progress]
	for index: int in range(maxi(progress - 1, 0), mini(progress + 1, path.size() - 1)):
		var a: Vector2 = Vector2(path[index].x, path[index].z)
		var b: Vector2 = Vector2(path[index + 1].x, path[index + 1].z)
		var near: Vector2 = Geometry2D.get_closest_point_to_segment(place, a, b)
		if near.distance_to(place) < best:
			best = near.distance_to(place)
			result = path[index].lerp(path[index + 1], a.distance_to(near) / maxf(a.distance_to(b), 0.001))
	return result


## Waagerechte Richtung der Linie [param reach] Meter hinter [param from].
func _direction(from: Vector3, reach: float) -> Vector2:
	const SPAN: float = 1.5
	var step: Vector3 = _ahead(from, reach + SPAN) - _ahead(from, maxf(reach - SPAN, 0.0))
	return Vector2(step.x, step.z).normalized()


func _speed_to_stop() -> float:
	return sqrt(2.0 * _DECELERATION * 0.85 * stop_distance) if stop_distance > _AT_STOP else 0.0


## Nächster Punkt voraus. Der Blick über mehrere Meter überspringt kurze Rücksprünge der Linie
## an Kreuzungen.
func _nearest(axle: Vector3) -> int:
	var result: int = progress
	for index: int in range(progress + 1, mini(progress + _WINDOW, path.size())):
		if axle.distance_squared_to(path[index]) <= axle.distance_squared_to(path[result]):
			result = index
	return result


func _ahead(from: Vector3, reach: float) -> Vector3:
	var left: float = reach
	var here: Vector3 = from
	for index: int in range(progress + 1, path.size()):
		var step: float = here.distance_to(path[index])
		if step >= left:
			return here.lerp(path[index], left / maxf(step, 0.001))
		left -= step
		here = path[index]
	return path[-1]


## Tempo, mit dem sich jede Kurve in Sicht noch bequem anbremsen lässt. Schneller wird der Bus erst
## wieder, wenn auch sein Heck die Kurve verlassen hat.
func _safe_speed() -> float:
	var result: float = target_speed
	var distance: float = 0.0
	var first: int = maxi(progress, 4)
	while first > 4 and distance > -bus.spec.length:
		first -= 1
		distance -= path[first].distance_to(path[first + 1])
	for index: int in range(first, path.size() - 4):
		distance += path[index].distance_to(path[index + 1])
		if distance > _LOOK_AHEAD:
			break
		var before: Vector3 = path[index] - path[index - 4]
		var after: Vector3 = path[index + 4] - path[index]
		var bend: float = Vector2(before.x, before.z).angle_to(Vector2(after.x, after.z))
		var curvature: float = absf(bend) / maxf((before.length() + after.length()) * 0.5, 0.5)
		var corner: float = minf(sqrt(_LATERAL / maxf(curvature, 0.001)), _TIGHT / maxf(curvature, 0.001))
		result = minf(result, sqrt(corner * corner + 2.0 * _DECELERATION * maxf(0.0, distance - 4.0)))
	return maxf(result, 1.8)
