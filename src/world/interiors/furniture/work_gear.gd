class_name WorkGear
extends RefCounted
## Ausstattung von Werkstatt, Feuerwehr, Waschhalle und Veranstaltungssaal. Vorderseite ist +z.

const Look := InteriorCanvas.Look
const _STEEL: Color = Color(0.6, 0.61, 0.62)
const _DARK: Color = Color(0.08, 0.08, 0.085)


static func workbench(canvas: InteriorCanvas, at: Transform3D, width: float, accent: Color) -> void:
	canvas.box(at, Vector3(0.0, 0.87, 0.0), Vector3(width, 0.06, 0.7), Color(0.58, 0.42, 0.26), Look.WOOD, 0.3, 0)
	for side: float in [-1.0, 1.0] as Array[float]:
		canvas.box(at, Vector3(side * (width * 0.5 - 0.27), 0.42, 0.0), Vector3(0.5, 0.84, 0.6), accent, Look.PAINT, 0.5)
		for drawer: int in 4:
			canvas.box(
				at, Vector3(side * (width * 0.5 - 0.27), 0.16 + drawer * 0.2, 0.31), Vector3(0.44, 0.17, 0.02), accent * 0.85,
				Look.PAINT, 0.5, 0
			)
			canvas.box(
				at, Vector3(side * (width * 0.5 - 0.27), 0.2 + drawer * 0.2, 0.33), Vector3(0.3, 0.018, 0.02), _STEEL,
				Look.METAL, 0.6, 0
			)
	canvas.box(at, Vector3(0.0, 1.5, -0.33), Vector3(width, 1.1, 0.03), Color(0.5, 0.52, 0.54), Look.PAINT, 0.3, 0)
	var x: float = -width * 0.5 + 0.12
	while x < width * 0.5 - 0.1:
		var tall: float = canvas.random.randf_range(0.14, 0.36)
		canvas.box(at, Vector3(x, 1.9 - tall * 0.5, -0.3), Vector3(0.03, tall, 0.02), _STEEL, Look.METAL, 0.6, 0)
		canvas.box(
			at, Vector3(x, 1.9 - tall, -0.3), Vector3(canvas.random.randf_range(0.04, 0.09), 0.07, 0.025),
			canvas.pick(Assortment.bright()), Look.PAINT, 0.4, 0
		)
		x += canvas.random.randf_range(0.1, 0.17)
	canvas.box(at, Vector3(width * 0.28, 0.97, 0.12), Vector3(0.16, 0.16, 0.3), accent * 0.7, Look.METAL, 0.5)
	Shelving.fill(canvas, at, Vector3(-width * 0.4, 0.9, 0.05), width * 0.5, 0.3, 0.3, Assortment.Topic.TOOLS)
	canvas.obstruct(at, Vector3(0.0, 0.95, 0.0), Vector3(width, 1.9, 0.72))


static func tyres(canvas: InteriorCanvas, at: Transform3D, count: int) -> void:
	for tyre: int in count:
		canvas.turned(
			at, Vector3(canvas.random.randf_range(-0.02, 0.02), tyre * 0.22, canvas.random.randf_range(-0.02, 0.02)),
			[
				Vector2(0.19, 0.2), Vector2(0.28, 0.215), Vector2(0.325, 0.17), Vector2(0.325, 0.045), Vector2(0.28, 0.0)
			], _DARK * 1.4, Look.CLOTH, 0.0
		)
	canvas.obstruct(at, Vector3(0.0, count * 0.11, 0.0), Vector3(0.62, count * 0.22, 0.62))


## Zweisäulen-Hebebühne mit Auto; [param lift] ist die Hubhöhe.
static func car_lift(canvas: InteriorCanvas, at: Transform3D, accent: Color, raise: float) -> void:
	for side: float in [-1.0, 1.0] as Array[float]:
		canvas.box(at, Vector3(side * 1.55, 1.3, 0.0), Vector3(0.3, 2.6, 0.36), accent, Look.PAINT, 0.5)
		canvas.box(at, Vector3(side * 1.55, 0.02, 0.0), Vector3(0.6, 0.04, 0.8), accent * 0.8)
		canvas.box(at, Vector3(side * 1.36, raise + 0.1, 0.0), Vector3(0.16, 0.36, 0.3), Color(0.3, 0.3, 0.31))
		for arm: float in [-1.0, 1.0] as Array[float]:
			canvas.box(
				at * Transform3D(Basis(Vector3.UP, side * arm * 0.7), Vector3(side * 1.05, raise + 0.05, arm * 0.42)),
				Vector3.ZERO, Vector3(0.95, 0.08, 0.1), Color(0.3, 0.3, 0.31), Look.PAINT, 0.4, 0
			)
		canvas.obstruct(at, Vector3(side * 1.55, 1.3, 0.0), Vector3(0.36, 2.6, 0.42))
	canvas.box(at, Vector3(0.0, 2.62, 0.0), Vector3(3.4, 0.08, 0.2), accent, Look.PAINT, 0.5, 0)
	var look: int = canvas.random.randi() & 0xFFFF
	car(canvas, at.translated_local(Vector3(0.0, raise + 0.1, 0.0)), look, CarLibrary.paint_of(look))
	if raise < 1.5:
		canvas.obstruct(at, Vector3(0.0, raise + 0.7, 0.0), Vector3(1.8, 1.5, 4.1))


## Auto wie auf den Parkplätzen draußen; Räder auf dem Boden.
static func car(canvas: InteriorCanvas, at: Transform3D, look: int, paint: Color) -> void:
	var body: SurfaceBuilder = CarMesher.build(CarLibrary.model_of(look))
	for index: int in body.vertices.size():
		# Durchsichtige Farbe steht für den Lack des einzelnen Wagens.
		var color: Color = body.colors[index]
		canvas.solid.add_vertex(
			at * body.vertices[index], at.basis * body.normals[index],
			body.uvs[index], paint if color.a < 0.5 else Color(color, 1.0)
		)
		canvas.solid.add_second_uv(Vector2(Look.PAINT, 1.0 - body.custom[index * 4]))
	var base: int = canvas.solid.vertices.size() - body.vertices.size()
	for corner: int in body.indices:
		canvas.solid.indices.append(base + corner)


static func _rounded(
	canvas: InteriorCanvas, at: Transform3D, center: Vector3, size: Vector3, radius: float, color: Color, gloss: float
) -> void:
	ShapeKit.rounded_box(canvas.solid, at.translated_local(center), size, radius, color, 3)
	canvas.finish(Look.PAINT, gloss)


## Löschfahrzeug, Front bei +z; [param size] verkleinert es für niedrige Hallen.
static func fire_engine(canvas: InteriorCanvas, place: Transform3D, size: float) -> void:
	var at: Transform3D = place.scaled_local(Vector3.ONE * size)
	const RED: Color = Color(0.74, 0.06, 0.05)
	const LENGTH: float = 6.8
	_rounded(canvas, at, Vector3(0.0, 1.62, -0.9), Vector3(2.35, 2.1, LENGTH - 1.8), 0.06, RED, 0.8)
	_rounded(canvas, at, Vector3(0.0, 1.55, 2.5), Vector3(2.3, 1.95, 1.75), 0.18, RED, 0.8)
	canvas.box(at, Vector3(0.0, 1.95, 3.36), Vector3(2.0, 0.8, 0.05), Color(0.05, 0.06, 0.07), Look.PAINT, 1.0, 0)
	canvas.box(at, Vector3(0.0, 0.62, 3.4), Vector3(2.3, 0.42, 0.22), Color(0.9, 0.9, 0.88), Look.PAINT, 0.5, 0)
	canvas.label(at, Vector3(0.0, 1.38, 3.4), "FEUERWEHR", 0.2, 1.6, Color.WHITE)
	for side: float in [-1.0, 1.0] as Array[float]:
		canvas.box(at, Vector3(side * 0.85, 0.95, 3.4), Vector3(0.36, 0.2, 0.06), Color(0.88, 0.9, 0.92), Look.PAINT, 1.0, 0)
		canvas.box(at, Vector3(side * 1.16, 1.95, 2.55), Vector3(0.03, 0.7, 1.2), Color(0.05, 0.06, 0.07), Look.PAINT, 1.0, 0)
		canvas.box(
			at, Vector3(side * 1.185, 0.98, -0.2), Vector3(0.012, 0.16, LENGTH - 0.6), Color(0.95, 0.94, 0.9), Look.PAINT,
			0.6, 0
		)
		for shutter: int in 3:
			canvas.box(
				at, Vector3(side * 1.18, 1.78, -2.6 + shutter * 1.55), Vector3(0.02, 1.3, 1.4), Color(0.68, 0.69, 0.7),
				Look.METAL, 0.7, 0
			)
		canvas.turned(
			at, Vector3(side * 0.8, 2.56, 2.6), [Vector2(0.0, 0.18), Vector2(0.1, 0.15), Vector2(0.13, 0.0)],
			Color(0.05, 0.15, 0.85), Look.GLOW, 0.0
		)
		for axle: float in [-2.2, 1.9] as Array[float]:
			var wheel: Transform3D = at * Transform3D(Basis(Vector3.BACK, -PI * 0.5 * side), Vector3(side * 0.95, 0.48, axle))
			canvas.turned(
				wheel, Vector3.ZERO,
				[Vector2(0.0, 0.2), Vector2(0.27, 0.18), Vector2(0.32, 0.25), Vector2(0.46, 0.24), Vector2(0.48, 0.0)],
				_DARK * 1.3, Look.PAINT, 0.2
			)
			canvas.turned(
				wheel, Vector3.ZERO, [Vector2(0.0, 0.21), Vector2(0.27, 0.19)], Color(0.86, 0.86, 0.85), Look.PAINT, 0.6
			)
	for rung: int in 9:
		canvas.tube(at, Vector3(-0.3, 2.78, -3.1 + rung * 0.45), Vector3(0.3, 2.78, -3.1 + rung * 0.45), 0.018, _STEEL)
	for side: float in [-0.3, 0.3] as Array[float]:
		canvas.tube(at, Vector3(side, 2.78, -3.3), Vector3(side, 2.78, 0.7), 0.026, _STEEL)
	canvas.obstruct(place, Vector3(0.0, 1.4, 0.0) * size, Vector3(2.4, 2.8, LENGTH) * size)


## Spinde mit Einsatzkleidung.
static func lockers(canvas: InteriorCanvas, at: Transform3D, count: int) -> void:
	for index: int in count:
		var x: float = (index - (count - 1) * 0.5) * 0.45
		canvas.box(at, Vector3(x, 1.0, -0.2), Vector3(0.43, 2.0, 0.04), Color(0.55, 0.57, 0.6), Look.PAINT, 0.4)
		canvas.box(at, Vector3(x - 0.215, 1.0, 0.0), Vector3(0.02, 2.0, 0.44), Color(0.5, 0.52, 0.55), Look.PAINT, 0.4)
		canvas.goods.add(
			Goods.Form.GARMENT, at * Transform3D(Basis(), Vector3(x, 0.75, -0.02)), Vector3(0.4, 0.85, 0.12),
			Color(0.12, 0.13, 0.19), Color.WHITE, 0.0
		)
		canvas.box(at, Vector3(x, 1.12, 0.045), Vector3(0.3, 0.05, 0.01), Color(0.85, 0.85, 0.3), Look.PAINT, 0.4, 0)
		canvas.goods.add(
			Goods.Form.LOAF, at * Transform3D(Basis(), Vector3(x, 1.72, 0.0)), Vector3(0.27, 0.19, 0.31),
			Color(0.9, 0.9, 0.82), Color.WHITE, 0.0
		)
		for boot: float in [-0.08, 0.08] as Array[float]:
			canvas.goods.add(
				Goods.Form.CAN, at * Transform3D(Basis(), Vector3(x + boot, 0.06, 0.02)), Vector3(0.11, 0.33, 0.13),
				_DARK * 1.5, _DARK, 0.0
			)
	canvas.box(at, Vector3(0.0, 0.03, 0.0), Vector3(count * 0.45, 0.06, 0.46), Color(0.5, 0.52, 0.55))
	canvas.box(at, Vector3(0.0, 1.69, 0.0), Vector3(count * 0.45, 0.025, 0.44), Color(0.5, 0.52, 0.55), Look.PAINT, 0.4, 0)
	canvas.obstruct(at, Vector3(0.0, 1.0, 0.0), Vector3(count * 0.45, 2.0, 0.48))


## Waschbürste, stehend.
static func wash_brush(canvas: InteriorCanvas, at: Transform3D, color: Color) -> void:
	canvas.tube(at, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 2.7, 0.0), 0.07, _STEEL)
	canvas.turned(
		at, Vector3(0.0, 0.25, 0.0),
		[Vector2(0.1, 2.2), Vector2(0.45, 2.15), Vector2(0.47, 1.1), Vector2(0.45, 0.05), Vector2(0.1, 0.0)], color,
		Look.CLOTH, 0.0
	)
	canvas.obstruct(at, Vector3(0.0, 1.3, 0.0), Vector3(0.8, 2.6, 0.8))


## Bühne mit Vorhang, Pult und Scheinwerfern; [param size] ist Breite, Höhe des Podests, Tiefe.
static func stage(canvas: InteriorCanvas, at: Transform3D, size: Vector3, ceiling: float, curtain: Color) -> void:
	canvas.box(at, Vector3(0.0, size.y * 0.5, 0.0), size, Color(0.3, 0.2, 0.13), Look.WOOD, 0.3)
	canvas.box(
		at, Vector3(0.0, size.y + 0.012, 0.0), Vector3(size.x, 0.024, size.z), Color(0.36, 0.25, 0.17), Look.PLANKS, 0.5,
		0
	)
	var high: float = ceiling - size.y - 0.1
	var back: float = -size.z * 0.5 + 0.12
	_folds(canvas, at, Vector3(-size.x * 0.5, size.y, back), size.x, high, curtain * 0.8)
	for side: float in [-1.0, 1.0] as Array[float]:
		var start: float = -size.x * 0.5 if side < 0.0 else size.x * 0.5 - size.x * 0.16
		_folds(canvas, at, Vector3(start, size.y, size.z * 0.5 - 0.25), size.x * 0.16, high, curtain)
		for step: int in 3:
			var tread: Vector3 = Vector3(
				side * (size.x * 0.5 - 0.6), (step + 1) * size.y * 0.125, size.z * 0.5 + 0.15 + (2 - step) * 0.28
			)
			canvas.box(at, tread, Vector3(1.0, (step + 1) * size.y * 0.25, 0.28), Color(0.34, 0.24, 0.16), Look.WOOD, 0.3)
			canvas.obstruct(at, tread, Vector3(1.0, (step + 1) * size.y * 0.25, 0.28))
	canvas.box(
		at, Vector3(0.0, ceiling - 0.45, size.z * 0.5 - 0.12), Vector3(size.x, 0.9, 0.06), curtain, Look.CLOTH, 0.0, 0
	)
	canvas.tube(
		at, Vector3(-size.x * 0.5, ceiling - 0.35, size.z * 0.5 + 2.4),
		Vector3(size.x * 0.5, ceiling - 0.35, size.z * 0.5 + 2.4), 0.04, _STEEL
	)
	for lamp: int in 6:
		var spot: Transform3D = at * Transform3D(
			Basis(Vector3.RIGHT, 0.9), Vector3((lamp - 2.5) * size.x / 7.0, ceiling - 0.6, size.z * 0.5 + 2.35)
		)
		canvas.turned(
			spot, Vector3.ZERO, [Vector2(0.0, 0.3), Vector2(0.09, 0.28), Vector2(0.12, 0.0)], _DARK * 1.4, Look.PAINT, 0.4
		)
	canvas.box(
		at, Vector3(size.x * 0.22, size.y + 0.55, size.z * 0.15), Vector3(0.6, 1.1, 0.4), Color(0.5, 0.35, 0.22),
		Look.WOOD, 0.5
	)
	canvas.tube(
		at, Vector3(size.x * 0.22, size.y + 1.1, size.z * 0.15 - 0.1),
		Vector3(size.x * 0.22, size.y + 1.45, size.z * 0.15 - 0.22), 0.008, _DARK
	)
	canvas.obstruct(at, Vector3(0.0, size.y * 0.5, 0.0), size)


static func _folds(
	canvas: InteriorCanvas, at: Transform3D, from: Vector3, width: float, height: float, color: Color
) -> void:
	var count: int = ceili(width / 0.16)
	for fold: int in count:
		var x: float = from.x + width * (fold + 0.5) / count
		canvas.tube(
			at, Vector3(x, from.y + 0.02, from.z), Vector3(x, from.y + height, from.z), width / count * 0.62,
			color * (0.88 + 0.12 * (fold % 2)), Look.CLOTH
		)
