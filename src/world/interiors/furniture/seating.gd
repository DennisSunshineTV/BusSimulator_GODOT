class_name Seating
extends RefCounted
## Stühle, Tische, Sofas, Pflanzen und Lampen. Vorderseite ist +z.

const Look := InteriorCanvas.Look
const _LEG: Color = Color(0.16, 0.16, 0.17)
const _GREENS: PackedColorArray = [Color(0.16, 0.3, 0.12), Color(0.2, 0.37, 0.15), Color(0.13, 0.26, 0.13)]


static func chair(canvas: InteriorCanvas, at: Transform3D, wood: Color, cushion: Color) -> void:
	const HIGH: float = 0.46
	for x: float in [-0.18, 0.18] as Array[float]:
		canvas.tube(at, Vector3(x, 0.0, 0.18), Vector3(x, HIGH, 0.17), 0.016, wood, Look.WOOD)
		canvas.tube(at, Vector3(x, 0.0, -0.21), Vector3(x, HIGH, -0.18), 0.016, wood, Look.WOOD)
		canvas.tube(at, Vector3(x, HIGH, -0.18), Vector3(x * 0.96, 0.88, -0.23), 0.016, wood, Look.WOOD)
	canvas.box(at, Vector3(0.0, HIGH, 0.0), Vector3(0.42, 0.03, 0.42), wood, Look.WOOD, 0.4, 0)
	canvas.box(at, Vector3(0.0, HIGH + 0.03, 0.01), Vector3(0.39, 0.035, 0.38), cushion, Look.CLOTH, 0.0)
	for rail: int in 2:
		canvas.box(
			at, Vector3(0.0, 0.66 + rail * 0.16, -0.212 - rail * 0.012), Vector3(0.35, 0.09, 0.016), wood, Look.WOOD, 0.4, 0
		)


## Stapelstuhl mit Metallgestell.
static func stacking_chair(canvas: InteriorCanvas, at: Transform3D, color: Color) -> void:
	for x: float in [-0.21, 0.21] as Array[float]:
		canvas.tube(at, Vector3(x, 0.0, 0.2), Vector3(x, 0.45, 0.14), 0.011, Color(0.6, 0.61, 0.62))
		canvas.tube(at, Vector3(x, 0.0, -0.24), Vector3(x, 0.85, -0.2), 0.011, Color(0.6, 0.61, 0.62))
	canvas.box(at, Vector3(0.0, 0.46, 0.0), Vector3(0.43, 0.04, 0.42), color, Look.CLOTH, 0.0, 0)
	canvas.box(at, Vector3(0.0, 0.72, -0.21), Vector3(0.42, 0.26, 0.03), color, Look.CLOTH, 0.0, 0)


static func table(canvas: InteriorCanvas, at: Transform3D, size: Vector3, wood: Color) -> void:
	canvas.box(at, Vector3(0.0, size.y - 0.018, 0.0), Vector3(size.x, 0.036, size.z), wood, Look.WOOD, 0.5, 0)
	for x: float in [-1.0, 1.0] as Array[float]:
		for z: float in [-1.0, 1.0] as Array[float]:
			canvas.box(
				at, Vector3(x * (size.x * 0.5 - 0.06), size.y * 0.5 - 0.02, z * (size.z * 0.5 - 0.06)),
				Vector3(0.055, size.y - 0.04, 0.055), wood * 0.8, Look.WOOD
			)
	canvas.obstruct(at, Vector3(0.0, size.y * 0.5, 0.0), size)


static func round_table(canvas: InteriorCanvas, at: Transform3D, radius: float, height: float, top: Color) -> void:
	canvas.turned(
		at, Vector3(0.0, height, 0.0),
		[Vector2(0.0, 0.0), Vector2(radius, 0.0), Vector2(radius, -0.03), Vector2(0.0, -0.03)], top, Look.WOOD, 0.5
	)
	canvas.tube(at, Vector3(0.0, 0.02, 0.0), Vector3(0.0, height - 0.03, 0.0), 0.035, _LEG)
	canvas.turned(
		at, Vector3.ZERO, [Vector2(0.0, 0.03), Vector2(radius * 0.6, 0.015), Vector2(radius * 0.6, 0.0)], _LEG,
		Look.METAL, 0.5
	)
	canvas.obstruct(at, Vector3(0.0, height * 0.5, 0.0), Vector3(radius * 1.6, height, radius * 1.6))


## Esstisch mit Stühlen, Tischdecke und Gedeck.
static func dining_set(
	canvas: InteriorCanvas, at: Transform3D, seats: int, wood: Color, cloth: Color, guests: int
) -> void:
	var width: float = 0.8 if seats == 2 else 1.3
	var size: Vector3 = Vector3(width, 0.75, 0.8)
	table(canvas, at, size, wood)
	canvas.box(
		at * Transform3D(Basis(Vector3.UP, 0.0), Vector3.ZERO), Vector3(0.0, 0.753, 0.0), Vector3(0.45, 0.006, 0.82),
		cloth, Look.CLOTH, 0.0, 0
	)
	canvas.turned(
		at, Vector3(0.0, 0.757, 0.0), [Vector2(0.018, 0.12), Vector2(0.03, 0.09), Vector2(0.03, 0.0)],
		Color(0.8, 0.86, 0.84), Look.PAINT, 0.9
	)
	canvas.goods.add(
		Goods.Form.BALL, at * Transform3D(Basis(), Vector3(0.0, 0.87, 0.0)), Vector3.ONE * 0.07, Color(0.8, 0.3, 0.35),
		Color.WHITE, 0.0
	)
	var columns: int = floori(seats / 2.0)
	var placed: int = 0
	for column: int in columns:
		for side: float in [-1.0, 1.0] as Array[float]:
			var x: float = (column - (columns - 1) * 0.5) * 0.62
			var turn: Basis = Basis(Vector3.UP, PI if side > 0.0 else 0.0)
			var seat: Transform3D = at * Transform3D(
				turn.rotated(Vector3.UP, canvas.random.randf_range(-0.12, 0.12)), Vector3(x, 0.0, side * 0.62)
			)
			chair(canvas, seat, wood * 0.85, cloth)
			canvas.turned(
				at, Vector3(x, 0.757, side * 0.25),
				[Vector2(0.0, 0.006), Vector2(0.09, 0.006), Vector2(0.12, 0.016), Vector2(0.07, 0.0)], Color(0.92, 0.92, 0.9),
				Look.PAINT, 0.8
			)
			if placed < guests and canvas.random.randf() < 0.7:
				placed += 1
				canvas.spot(seat, Vector3(0.0, 0.0, 0.2), false, false, true)
				canvas.turned(
					at, Vector3(x + 0.19, 0.757, side * 0.2), [Vector2(0.035, 0.13), Vector2(0.03, 0.0)], Color(0.72, 0.45, 0.12),
					Look.PAINT, 0.9
				)


static func sofa(canvas: InteriorCanvas, at: Transform3D, width: float, color: Color) -> void:
	canvas.box(at, Vector3(0.0, 0.25, 0.0), Vector3(width, 0.3, 0.78), color * 0.9, Look.CLOTH, 0.0)
	var seats: int = maxi(1, roundi(width / 0.7))
	for seat: int in seats:
		var x: float = (seat - (seats - 1) * 0.5) * (width - 0.24) / seats
		canvas.box(at, Vector3(x, 0.44, 0.06), Vector3((width - 0.28) / seats, 0.12, 0.6), color, Look.CLOTH, 0.0)
		canvas.box(at, Vector3(x, 0.68, -0.28), Vector3((width - 0.28) / seats, 0.4, 0.16), color, Look.CLOTH, 0.0)
	for side: float in [-1.0, 1.0] as Array[float]:
		canvas.box(
			at, Vector3(side * (width * 0.5 - 0.07), 0.38, 0.0), Vector3(0.14, 0.52, 0.78), color * 0.95, Look.CLOTH, 0.0
		)
	canvas.obstruct(at, Vector3(0.0, 0.4, 0.0), Vector3(width, 0.8, 0.78))


static func stool(canvas: InteriorCanvas, at: Transform3D, height: float, color: Color) -> void:
	canvas.turned(
		at, Vector3(0.0, height, 0.0), [Vector2(0.0, 0.05), Vector2(0.17, 0.04), Vector2(0.18, 0.0), Vector2(0.0, 0.0)],
		color, Look.CLOTH, 0.0
	)
	canvas.tube(at, Vector3(0.0, 0.02, 0.0), Vector3(0.0, height, 0.0), 0.022, Color(0.6, 0.61, 0.62))
	canvas.turned(
		at, Vector3.ZERO, [Vector2(0.0, 0.025), Vector2(0.2, 0.01), Vector2(0.2, 0.0)], Color(0.6, 0.61, 0.62),
		Look.METAL, 0.6
	)


static func plant(canvas: InteriorCanvas, at: Transform3D, height: float) -> void:
	canvas.turned(
		at, Vector3.ZERO, [Vector2(0.15, 0.34), Vector2(0.17, 0.34), Vector2(0.12, 0.0)], Color(0.82, 0.81, 0.78),
		Look.PAINT, 0.5
	)
	canvas.turned(at, Vector3.ZERO, [Vector2(0.0, 0.31), Vector2(0.15, 0.31)], Color(0.16, 0.11, 0.08), Look.CLOTH, 0.0)
	for leaf: int in 26:
		var turn: float = leaf * 2.4 + canvas.random.randf()
		var rise: float = canvas.random.randf_range(0.35, 1.0)
		var root: Vector3 = Vector3(0.0, 0.3 + (height - 0.45) * rise * 0.55, 0.0)
		var tip: Vector3 = root + Vector3(cos(turn), canvas.random.randf_range(0.5, 1.4), sin(turn)) * (height - 0.3) * 0.32
		_leaf(canvas, at, root, tip, canvas.pick(_GREENS) * canvas.random.randf_range(0.85, 1.25))
	canvas.obstruct(at, Vector3(0.0, height * 0.5, 0.0), Vector3(0.36, height, 0.36))


static func _leaf(canvas: InteriorCanvas, at: Transform3D, root: Vector3, tip: Vector3, color: Color) -> void:
	var way: Vector3 = tip - root
	var side: Vector3 = way.cross(Vector3.UP).normalized() * way.length() * 0.17
	var middle: Vector3 = root + way * 0.55 + Vector3.UP * way.length() * 0.09
	for face: float in [-1.0, 1.0] as Array[float]:
		canvas.solid.add_quad(
			at * root, at * (middle + side * face), at * tip, at * (middle - side * face), Rect2(0.0, 0.0, 0.1, 0.2), color
		)
	canvas.finish(Look.PAINT, 0.4)


## Pendelleuchte über einem Tisch, hängt an der Decke in Höhe [param ceiling].
static func pendant(canvas: InteriorCanvas, at: Transform3D, ceiling: float, height: float, shade: Color) -> void:
	canvas.tube(at, Vector3(0.0, height + 0.2, 0.0), Vector3(0.0, ceiling, 0.0), 0.006, _LEG)
	canvas.turned(
		at, Vector3(0.0, height, 0.0), [Vector2(0.03, 0.22), Vector2(0.09, 0.19), Vector2(0.19, 0.0)], shade, Look.PAINT,
		0.5
	)
	canvas.turned(
		at, Vector3(0.0, height, 0.0),
		[Vector2(0.06, 0.09), Vector2(0.065, 0.05), Vector2(0.03, 0.0), Vector2(0.0, -0.005)], Color(1.0, 0.82, 0.55),
		Look.GLOW, 0.0
	)


## Bild im Rahmen an der Wand.
static func picture(canvas: InteriorCanvas, at: Transform3D, size: Vector2) -> void:
	const MOODS: PackedColorArray = [
		Color(0.35, 0.47, 0.55), Color(0.62, 0.5, 0.3), Color(0.3, 0.42, 0.28), Color(0.6, 0.35, 0.27), Color(0.7, 0.68, 0.6),
	]
	canvas.box(
		at, Vector3(0.0, 1.6, 0.012), Vector3(size.x + 0.07, size.y + 0.07, 0.024), Color(0.2, 0.14, 0.09), Look.WOOD,
		0.4, 0
	)
	var sky: Color = canvas.pick(MOODS)
	canvas.box(at, Vector3(0.0, 1.6, 0.026), Vector3(size.x, size.y, 0.004), sky, Look.PAINT, 0.3, 0)
	canvas.box(
		at, Vector3(0.0, 1.6 - size.y * 0.3, 0.028), Vector3(size.x, size.y * 0.4, 0.004), canvas.pick(MOODS) * 0.7,
		Look.PAINT, 0.3, 0
	)
	canvas.box(
		at, Vector3(size.x * 0.17, 1.6 - size.y * 0.06, 0.029), Vector3(size.x * 0.25, size.y * 0.24, 0.004),
		canvas.pick(MOODS), Look.PAINT, 0.3, 0
	)
