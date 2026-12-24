class_name CarShape
extends RefCounted
## Form eines Autos als Kurven über der Länge, gemessen ab der vorderen Stoßstange.

enum Id { COMPACT, ESTATE, SUV, VAN }

## Wie weit Scheinwerfer und Rückleuchten um die Ecken greifen.
const LAMP_FRONT: float = 0.34
const LAMP_REAR: float = 0.2

var length: float
var axles: Vector2
var wheel_radius: float = 0.31
## Halbe Breite an der breitesten Stelle.
var width: PackedVector2Array
## Oberkante in Wagenmitte: Haube, Scheibe, Dach und Heck.
var top: PackedVector2Array
## Unterkante der Seitenfenster.
var belt: PackedVector2Array
var sill: float = 0.23
## Windschutzscheibe und Heckscheibe (von, bis).
var windscreen: Vector2
var rear_window: Vector2
## Seitenfenster; dazwischen liegen Säulen.
var windows: Array[Vector2] = []
## Türfugen.
var seams: PackedFloat32Array = []


static func create(id: Id) -> CarShape:
	match id:
		Id.COMPACT:
			return _compact()
		Id.ESTATE:
			return _estate()
		Id.SUV:
			return _suv()
	return _van()


static func _compact() -> CarShape:
	var shape: CarShape = CarShape.new()
	shape.length = 4.05
	shape.axles = Vector2(0.78, 3.33)
	shape.width = [
		Vector2(0.0, 0.58), Vector2(0.05, 0.71), Vector2(0.2, 0.8), Vector2(0.6, 0.855), Vector2(1.4, 0.87),
		Vector2(3.0, 0.87), Vector2(3.6, 0.84), Vector2(3.95, 0.76), Vector2(4.05, 0.68)
	]
	shape.top = [
		Vector2(0.0, 0.66), Vector2(0.05, 0.73), Vector2(0.18, 0.79), Vector2(0.5, 0.86), Vector2(1.02, 0.94),
		Vector2(1.72, 1.36), Vector2(2.05, 1.45), Vector2(2.7, 1.47), Vector2(3.3, 1.42), Vector2(3.55, 1.35),
		Vector2(3.93, 0.97), Vector2(4.02, 0.8), Vector2(4.05, 0.62)
	]
	shape.belt = [Vector2(0.0, 0.9), Vector2(1.0, 0.91), Vector2(2.4, 0.94), Vector2(4.05, 1.0)]
	shape.windscreen = Vector2(1.04, 1.74)
	shape.rear_window = Vector2(3.56, 3.9)
	shape.windows = [Vector2(1.36, 2.28), Vector2(2.36, 3.12), Vector2(3.2, 3.46)]
	shape.seams = [1.3, 2.32, 3.16]
	return shape


static func _estate() -> CarShape:
	var shape: CarShape = CarShape.new()
	shape.length = 4.66
	shape.axles = Vector2(0.88, 3.6)
	shape.wheel_radius = 0.32
	shape.width = [
		Vector2(0.0, 0.62), Vector2(0.05, 0.73), Vector2(0.22, 0.82), Vector2(0.7, 0.89), Vector2(1.6, 0.905),
		Vector2(3.6, 0.9), Vector2(4.25, 0.86), Vector2(4.56, 0.79), Vector2(4.66, 0.71)
	]
	shape.top = [
		Vector2(0.0, 0.66), Vector2(0.05, 0.72), Vector2(0.2, 0.78), Vector2(0.6, 0.86), Vector2(1.22, 0.95),
		Vector2(1.96, 1.36), Vector2(2.3, 1.45), Vector2(3.1, 1.48), Vector2(4.0, 1.43), Vector2(4.18, 1.38),
		Vector2(4.54, 0.98), Vector2(4.63, 0.82), Vector2(4.66, 0.62)
	]
	shape.belt = [Vector2(0.0, 0.91), Vector2(1.2, 0.92), Vector2(2.8, 0.95), Vector2(4.66, 1.0)]
	shape.windscreen = Vector2(1.24, 1.98)
	shape.rear_window = Vector2(4.19, 4.5)
	shape.windows = [Vector2(1.6, 2.5), Vector2(2.59, 3.32), Vector2(3.41, 4.06)]
	shape.seams = [1.52, 2.545, 3.36]
	return shape


static func _suv() -> CarShape:
	var shape: CarShape = CarShape.new()
	shape.length = 4.44
	shape.axles = Vector2(0.84, 3.5)
	shape.wheel_radius = 0.355
	shape.sill = 0.3
	shape.width = [
		Vector2(0.0, 0.66), Vector2(0.05, 0.76), Vector2(0.2, 0.84), Vector2(0.6, 0.905), Vector2(1.4, 0.92),
		Vector2(3.4, 0.92), Vector2(4.0, 0.89), Vector2(4.34, 0.82), Vector2(4.44, 0.74)
	]
	shape.top = [
		Vector2(0.0, 0.8), Vector2(0.05, 0.89), Vector2(0.16, 0.95), Vector2(0.5, 1.01), Vector2(1.14, 1.07),
		Vector2(1.8, 1.52), Vector2(2.12, 1.62), Vector2(2.9, 1.65), Vector2(3.75, 1.59), Vector2(3.96, 1.51),
		Vector2(4.3, 1.1), Vector2(4.41, 0.95), Vector2(4.44, 0.72)
	]
	shape.belt = [Vector2(0.0, 1.03), Vector2(1.1, 1.04), Vector2(2.6, 1.07), Vector2(4.44, 1.13)]
	shape.windscreen = Vector2(1.16, 1.82)
	shape.rear_window = Vector2(3.97, 4.27)
	shape.windows = [Vector2(1.48, 2.4), Vector2(2.49, 3.24), Vector2(3.33, 3.8)]
	shape.seams = [1.42, 2.445, 3.28]
	return shape


static func _van() -> CarShape:
	var shape: CarShape = CarShape.new()
	shape.length = 4.95
	shape.axles = Vector2(0.92, 3.92)
	shape.wheel_radius = 0.33
	shape.sill = 0.26
	shape.width = [
		Vector2(0.0, 0.68), Vector2(0.05, 0.78), Vector2(0.2, 0.87), Vector2(0.6, 0.94), Vector2(1.4, 0.95),
		Vector2(4.6, 0.95), Vector2(4.88, 0.91), Vector2(4.95, 0.85)
	]
	shape.top = [
		Vector2(0.0, 0.8), Vector2(0.05, 0.88), Vector2(0.18, 0.96), Vector2(0.5, 1.04), Vector2(0.95, 1.13),
		Vector2(1.6, 1.74), Vector2(1.95, 1.92), Vector2(2.6, 1.97), Vector2(4.5, 1.96), Vector2(4.78, 1.89),
		Vector2(4.9, 1.2), Vector2(4.94, 0.95), Vector2(4.95, 0.7)
	]
	shape.belt = [Vector2(0.0, 1.1), Vector2(1.0, 1.11), Vector2(2.6, 1.14), Vector2(4.95, 1.16)]
	shape.windscreen = Vector2(0.97, 1.62)
	shape.rear_window = Vector2(4.8, 4.88)
	shape.windows = [Vector2(1.32, 2.12)]
	shape.seams = [1.25, 2.18, 3.35]
	return shape


## Weich verbundener Kurvenwert an der Stelle [param at].
static func sample(curve: PackedVector2Array, at: float) -> float:
	var last: int = curve.size() - 1
	if at <= curve[0].x:
		return curve[0].y
	for index: int in range(1, last + 1):
		if at > curve[index].x:
			continue
		var before: Vector2 = curve[maxi(index - 2, 0)]
		var a: Vector2 = curve[index - 1]
		var b: Vector2 = curve[index]
		var after: Vector2 = curve[mini(index + 1, last)]
		var span: float = b.x - a.x
		var share: float = (at - a.x) / span
		# Steigungen begrenzt, damit die Kurve zwischen den Stützpunkten nicht überschwingt.
		var slope: float = (b.y - a.y) / span
		var start: float = _limited((b.y - before.y) / maxf(b.x - before.x, 0.001), slope)
		var end: float = _limited((after.y - a.y) / maxf(after.x - a.x, 0.001), slope)
		var s2: float = share * share
		var s3: float = s2 * share
		return (
			(2.0 * s3 - 3.0 * s2 + 1.0) * a.y + (s3 - 2.0 * s2 + share) * start * span
			+ (3.0 * s2 - 2.0 * s3) * b.y + (s3 - s2) * end * span
		)
	return curve[last].y


static func _limited(tangent: float, slope: float) -> float:
	if tangent * slope <= 0.0:
		return 0.0
	return clampf(tangent, -3.0 * absf(slope), 3.0 * absf(slope))


## Höhe des Radausschnitts über dem Boden oder die Schwellerhöhe.
func lower_edge(at: float) -> float:
	var radius: float = wheel_radius * 1.17
	for axle: float in [axles.x, axles.y] as Array[float]:
		var away: float = absf(at - axle)
		if away <= radius:
			return maxf(sill, wheel_radius + sqrt(maxf(radius * radius - away * away, 0.0)))
	return sill


## Stellen, an denen Querschnitte sitzen: Kurvenpunkte, Radausschnitte, Fenster- und Türkanten.
func stations() -> PackedFloat32Array:
	const ARCH_STEPS: int = 9
	var raw: PackedFloat32Array = [0.0, length]
	for point: Vector2 in top:
		raw.append(point.x)
	for window: Vector2 in windows:
		raw.append_array([window.x, window.y])
	raw.append_array([windscreen.x, windscreen.y, rear_window.x, rear_window.y])
	raw.append_array([LAMP_FRONT * 0.45, LAMP_FRONT, rear_window.y + 0.02, length - 0.03, length - LAMP_REAR])
	var radius: float = wheel_radius * 1.17
	for axle: float in [axles.x, axles.y] as Array[float]:
		raw.append_array([axle - radius - 0.012, axle + radius + 0.012])
		for step: int in ARCH_STEPS + 1:
			raw.append(axle - radius * cos(PI * step / ARCH_STEPS))
	raw.sort()
	var result: PackedFloat32Array = [raw[0]]
	for at: float in raw:
		if at - result[-1] > 0.011:
			result.append(at)
	result[-1] = length
	return result
