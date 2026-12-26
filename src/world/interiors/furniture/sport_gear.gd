class_name SportGear
extends RefCounted
## Fahrräder, Motorräder und Fitnessgeräte. Vorderseite ist +z.

const Look := InteriorCanvas.Look
const _DARK: Color = Color(0.1, 0.1, 0.11)
const _STEEL: Color = Color(0.62, 0.63, 0.65)
const _RUBBER: Color = Color(0.05, 0.05, 0.05)


## Speichenrad quer zu x mit der Nabe auf [param center].
static func _wheel(
	canvas: InteriorCanvas, at: Transform3D, center: Vector3, radius: float, width: float, rim: Color
) -> void:
	const PARTS: int = 22
	const SIDES: int = 6
	const SPOKES: int = 12
	var first: int = canvas.solid.vertices.size()
	for part: int in PARTS + 1:
		var angle: float = TAU * part / PARTS
		var out: Vector3 = Vector3(0.0, sin(angle), cos(angle))
		for side: int in SIDES + 1:
			var turn: float = TAU * side / SIDES
			var normal: Vector3 = Vector3.RIGHT * cos(turn) + out * sin(turn)
			canvas.solid.add_vertex(
				at * (center + out * radius + normal * width), at.basis * normal, Vector2.ZERO,
				_RUBBER if sin(turn) > -0.6 else rim
			)
	for part: int in PARTS:
		for side: int in SIDES:
			var a: int = first + part * (SIDES + 1) + side
			var b: int = a + SIDES + 1
			canvas.solid.add_triangle(a, b, b + 1)
			canvas.solid.add_triangle(a, b + 1, a + 1)
	for spoke: int in SPOKES:
		var angle: float = TAU * spoke / SPOKES
		var end: Vector3 = center + Vector3(0.0, sin(angle), cos(angle)) * radius
		canvas.solid.add_tube(at * center, at * end, 0.003, 0.003, 3, rim)
	canvas.finish(Look.PAINT, 0.2)
	canvas.tube(at, center - Vector3(0.05, 0.0, 0.0), center + Vector3(0.05, 0.0, 0.0), 0.022, _STEEL)


static func bicycle(canvas: InteriorCanvas, at: Transform3D, color: Color) -> void:
	const RADIUS: float = 0.33
	const BASE: float = 0.53
	var rear: Vector3 = Vector3(0.0, RADIUS + 0.02, -BASE)
	var front: Vector3 = Vector3(0.0, RADIUS + 0.02, BASE)
	_wheel(canvas, at, rear, RADIUS, 0.02, _STEEL)
	_wheel(canvas, at, front, RADIUS, 0.02, _STEEL)
	var crank: Vector3 = Vector3(0.0, 0.3, -0.08)
	var seat: Vector3 = Vector3(0.0, 0.82, -0.24)
	var head: Vector3 = Vector3(0.0, 0.84, 0.33)
	var frame: Array[PackedVector3Array] = [
		[crank, seat], [crank, head], [seat, head], [rear, crank], [rear, seat], [head, front],
	]
	for bar: PackedVector3Array in frame:
		canvas.tube(at, bar[0], bar[1], 0.019, color, Look.PAINT)
	canvas.tube(at, seat, seat + Vector3(0.0, 0.14, -0.04), 0.014, _STEEL)
	canvas.box(at, seat + Vector3(0.0, 0.16, -0.03), Vector3(0.14, 0.05, 0.25), _DARK, Look.CLOTH, 0.0, 0)
	canvas.tube(at, head, head + Vector3(0.0, 0.16, -0.03), 0.014, _STEEL)
	canvas.tube(at, head + Vector3(-0.28, 0.16, -0.06), head + Vector3(0.28, 0.16, -0.06), 0.013, _DARK)
	canvas.tube(at, crank - Vector3(0.12, 0.0, 0.0), crank + Vector3(0.12, 0.0, 0.0), 0.012, _STEEL)
	canvas.obstruct(at, Vector3(0.0, 0.5, 0.0), Vector3(0.45, 1.0, 1.7))


static func motorcycle(canvas: InteriorCanvas, at: Transform3D, color: Color) -> void:
	const RADIUS: float = 0.29
	_wheel(canvas, at, Vector3(0.0, RADIUS + 0.06, -0.68), RADIUS, 0.065, _STEEL)
	_wheel(canvas, at, Vector3(0.0, RADIUS + 0.06, 0.72), RADIUS, 0.055, _STEEL)
	canvas.box(at, Vector3(0.0, 0.42, 0.0), Vector3(0.3, 0.34, 0.5), _STEEL * 0.6, Look.METAL, 0.6, 0)
	_shell(canvas, at, Vector3(0.0, 0.8, 0.12), Vector3(0.32, 0.28, 0.58), color)
	_shell(canvas, at, Vector3(0.0, 0.79, -0.45), Vector3(0.26, 0.12, 0.75), _DARK)
	_shell(canvas, at, Vector3(0.0, 0.88, 0.52), Vector3(0.26, 0.26, 0.2), color)
	for x: float in [-0.09, 0.09] as Array[float]:
		canvas.tube(at, Vector3(x, RADIUS + 0.06, 0.72), Vector3(x, 1.0, 0.45), 0.022, _STEEL)
		canvas.tube(at, Vector3(x * 1.6, 0.3, 0.1), Vector3(x * 1.8, 0.42, -0.85), 0.035, _STEEL)
	canvas.tube(at, Vector3(-0.36, 1.03, 0.36), Vector3(0.36, 1.03, 0.36), 0.015, _DARK)
	canvas.obstruct(at, Vector3(0.0, 0.55, 0.0), Vector3(0.65, 1.1, 2.0))


static func _shell(canvas: InteriorCanvas, at: Transform3D, center: Vector3, size: Vector3, color: Color) -> void:
	ShapeKit.rounded_box(canvas.solid, at.translated_local(center), size, minf(size.x, size.y) * 0.4, color, 3)
	canvas.finish(Look.PAINT, 0.85)


## Laufband, 0,8 × 1,9 m.
static func treadmill(canvas: InteriorCanvas, at: Transform3D, accent: Color) -> void:
	canvas.box(at, Vector3(0.0, 0.1, 0.0), Vector3(0.8, 0.16, 1.8), _DARK, Look.PAINT, 0.4)
	canvas.box(at, Vector3(0.0, 0.184, 0.05), Vector3(0.52, 0.01, 1.6), Color(0.2, 0.2, 0.21), Look.CLOTH, 0.0, 0)
	for x: float in [-0.37, 0.37] as Array[float]:
		canvas.tube(at, Vector3(x, 0.15, -0.7), Vector3(x, 1.25, -0.82), 0.032, _STEEL)
		canvas.tube(at, Vector3(x, 1.0, -0.8), Vector3(x, 0.95, -0.15), 0.022, _DARK)
	canvas.box(at, Vector3(0.0, 1.28, -0.82), Vector3(0.82, 0.12, 0.16), accent, Look.PAINT, 0.5, 0)
	canvas.box(at, Vector3(0.0, 1.5, -0.85), Vector3(0.5, 0.32, 0.04), Color(0.2, 0.45, 0.6), Look.SCREEN, 0.8, 0)
	canvas.obstruct(at, Vector3(0.0, 0.7, 0.0), Vector3(0.82, 1.4, 1.9))


## Drückbank mit Hantel, 1,7 × 1,6 m.
static func weight_bench(canvas: InteriorCanvas, at: Transform3D, accent: Color) -> void:
	canvas.box(at, Vector3(0.0, 0.45, 0.1), Vector3(0.3, 0.09, 1.25), _DARK, Look.CLOTH, 0.0, 0)
	for z: float in [-0.4, 0.6] as Array[float]:
		canvas.box(at, Vector3(0.0, 0.2, z), Vector3(0.36, 0.4, 0.06), accent, Look.PAINT, 0.5)
	for x: float in [-0.52, 0.52] as Array[float]:
		canvas.box(at, Vector3(x, 0.55, -0.5), Vector3(0.07, 1.1, 0.07), accent, Look.PAINT, 0.5)
		canvas.box(at, Vector3(x, 0.03, -0.4), Vector3(0.07, 0.06, 0.6), accent, Look.PAINT, 0.5)
	barbell(canvas, at.translated_local(Vector3(0.0, 1.06, -0.44)))
	canvas.obstruct(at, Vector3(0.0, 0.6, 0.0), Vector3(1.7, 1.2, 1.4))


static func barbell(canvas: InteriorCanvas, at: Transform3D) -> void:
	canvas.tube(at, Vector3(-0.85, 0.0, 0.0), Vector3(0.85, 0.0, 0.0), 0.014, _STEEL)
	for side: float in [-1.0, 1.0] as Array[float]:
		for disc: int in 3:
			var x: float = side * (0.62 + disc * 0.05)
			canvas.solid.add_tube(
				at * Vector3(x - 0.018, 0.0, 0.0), at * Vector3(x + 0.018, 0.0, 0.0), 0.2 - disc * 0.04, 0.2 - disc * 0.04, 14,
				_DARK
			)
			for face: float in [-1.0, 1.0] as Array[float]:
				var lying: Transform3D = at * Transform3D(
					Basis(Vector3.BACK, -PI * 0.5 * face), Vector3(x + face * 0.018, 0.0, 0.0)
				)
				canvas.turned(lying, Vector3.ZERO, [Vector2(0.0, 0.001), Vector2(0.2 - disc * 0.04, 0.0)], _DARK, Look.PAINT, 0.4)
	canvas.finish(Look.PAINT, 0.4)


## Kabelzugturm mit Gewichten, 1,0 × 1,1 m.
static func cable_tower(canvas: InteriorCanvas, at: Transform3D, accent: Color) -> void:
	for x: float in [-0.42, 0.42] as Array[float]:
		canvas.box(at, Vector3(x, 1.05, -0.35), Vector3(0.09, 2.1, 0.12), accent, Look.PAINT, 0.5)
	canvas.box(at, Vector3(0.0, 2.08, -0.35), Vector3(0.94, 0.09, 0.14), accent, Look.PAINT, 0.5, 0)
	for plate: int in 12:
		canvas.box(at, Vector3(0.0, 0.18 + plate * 0.055, -0.35), Vector3(0.34, 0.045, 0.14), _DARK, Look.METAL, 0.4, 0)
	canvas.tube(at, Vector3(0.0, 0.84, -0.35), Vector3(0.0, 2.05, -0.35), 0.006, _STEEL)
	canvas.tube(at, Vector3(0.0, 2.05, -0.2), Vector3(0.0, 1.55, 0.02), 0.005, _STEEL)
	canvas.tube(at, Vector3(-0.4, 1.52, 0.02), Vector3(0.4, 1.52, 0.02), 0.016, _STEEL)
	canvas.box(at, Vector3(0.0, 0.45, 0.2), Vector3(0.4, 0.08, 0.4), _DARK, Look.CLOTH, 0.0, 0)
	canvas.box(at, Vector3(0.0, 0.2, 0.2), Vector3(0.07, 0.42, 0.07), accent)
	canvas.obstruct(at, Vector3(0.0, 1.0, 0.0), Vector3(1.0, 2.0, 0.95))
