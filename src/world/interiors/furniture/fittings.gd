class_name Fittings
extends RefCounted
## Besondere Ausstattung von Modegeschäft, Bank, Friseur und Büro. Vorderseite ist +z.

const Look := InteriorCanvas.Look
const _CHROME: Color = Color(0.66, 0.67, 0.68)
const _DARK: Color = Color(0.14, 0.145, 0.15)


## Kleiderstange mit Bügeln von [param from] nach [param to].
static func rail(canvas: InteriorCanvas, at: Transform3D, from: Vector3, to: Vector3) -> void:
	canvas.tube(at, from, to, 0.014, _CHROME)
	var length: float = from.distance_to(to)
	var along: Vector3 = (to - from) / length
	var turn: Basis = Basis(Vector3.UP.cross(along), Vector3.UP, along)
	var run: float = 0.05
	while run < length - 0.05:
		var color: Color = canvas.pick(Assortment.fabric())
		var tall: float = canvas.random.randf_range(0.6, 0.85)
		for _piece: int in canvas.random.randi_range(3, 7):
			if run > length - 0.05:
				return
			var tilt: Basis = turn.rotated(Vector3.UP, canvas.random.randf_range(-0.1, 0.1))
			canvas.goods.add(
				Goods.Form.GARMENT, at * Transform3D(tilt, from + along * run + Vector3.DOWN * (tall + 0.05)),
				Vector3(0.44, tall, 0.022), color * canvas.random.randf_range(0.93, 1.07), color, 0.0
			)
			run += canvas.random.randf_range(0.035, 0.055)
		run += 0.03


## Freistehender Ständer; ohne Preisschild eine Garderobe.
static func clothes_stand(canvas: InteriorCanvas, at: Transform3D, width: float, has_price: bool = true) -> void:
	for side: float in [-1.0, 1.0] as Array[float]:
		canvas.tube(at, Vector3(side * width * 0.5, 0.0, 0.0), Vector3(side * width * 0.5, 1.45, 0.0), 0.018, _CHROME)
		canvas.box(at, Vector3(side * width * 0.5, 0.02, 0.0), Vector3(0.05, 0.04, 0.6), _CHROME, Look.METAL)
	rail(canvas, at, Vector3(-width * 0.5, 1.35, 0.0), Vector3(width * 0.5, 1.35, 0.0))
	canvas.obstruct(at, Vector3(0.0, 0.7, 0.0), Vector3(width, 1.4, 0.5))
	if has_price:
		canvas.box(at, Vector3(0.0, 1.52, 0.0), Vector3(0.24, 0.17, 0.008), Color(0.85, 0.12, 0.1), Look.PAINT, 0.2, 0)
		canvas.label(at, Vector3(0.0, 1.52, 0.006), "%d,99" % canvas.random.randi_range(4, 24), 0.08, 0.2, Color.WHITE)


## Wandfeld mit Stange unten und Fächern darüber.
static func clothes_wall(canvas: InteriorCanvas, at: Transform3D, size: Vector3) -> void:
	canvas.box(
		at, Vector3(0.0, size.y * 0.5, -size.z * 0.5 + 0.015), Vector3(size.x, size.y, 0.03), Color(0.84, 0.83, 0.8)
	)
	canvas.box(at, Vector3(0.0, 0.06, 0.0), Vector3(size.x, 0.12, size.z), Color(0.7, 0.69, 0.67))
	Shelving.fill(
		canvas, at, Vector3(-size.x * 0.5 + 0.05, 0.12, size.z * 0.5 - 0.06), size.x - 0.1, 0.35, 0.3,
		Assortment.Topic.SHOES, 0.7
	)
	rail(canvas, at, Vector3(-size.x * 0.5 + 0.03, 1.36, 0.02), Vector3(size.x * 0.5 - 0.03, 1.36, 0.02))
	for level: int in 2:
		var y: float = 1.52 + level * 0.36
		if y + 0.3 > size.y:
			break
		canvas.box(
			at, Vector3(0.0, y - 0.012, 0.0), Vector3(size.x, 0.024, size.z * 0.86), Color(0.9, 0.89, 0.87), Look.PAINT, 0.3,
			0
		)
		for stack: int in floori(size.x / 0.34):
			var color: Color = canvas.pick(Assortment.fabric())
			for piece: int in canvas.random.randi_range(2, 5):
				canvas.goods.add(
					Goods.Form.BOX, at * Transform3D(Basis(), Vector3(-size.x * 0.5 + 0.18 + stack * 0.33, y + piece * 0.05, 0.02)),
					Vector3(0.28, 0.046, 0.3), color * canvas.random.randf_range(0.9, 1.08), color, 0.5
				)
	canvas.obstruct(at, Vector3(0.0, size.y * 0.5, 0.0), size)


## Schaufensterpuppe ohne Kopfdetails.
static func mannequin(canvas: InteriorCanvas, at: Transform3D) -> void:
	const SKIN: Color = Color(0.86, 0.84, 0.8)
	var top: Color = canvas.pick(Assortment.fabric())
	var legs: Color = canvas.pick(Assortment.fabric()) * 0.8
	canvas.turned(at, Vector3.ZERO, [Vector2(0.0, 0.03), Vector2(0.2, 0.02), Vector2(0.2, 0.0)], _CHROME, Look.METAL, 0.6)
	var flat: Transform3D = at * Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.68)), Vector3.ZERO)
	for side: float in [-1.0, 1.0] as Array[float]:
		canvas.turned(
			flat, Vector3(side * 0.085, 0.03, 0.0),
			[Vector2(0.09, 0.84), Vector2(0.075, 0.45), Vector2(0.05, 0.06), Vector2(0.045, 0.0)], legs, Look.CLOTH, 0.0
		)
		canvas.solid.add_tube(
			at * Vector3(side * 0.19, 1.42, 0.0), at * Vector3(side * 0.24, 0.92, 0.05), 0.048, 0.034, 8, top
		)
		canvas.finish(Look.CLOTH, 0.0)
	canvas.turned(flat, Vector3(0.0, 0.84, 0.0), [
		Vector2(0.0, 0.68), Vector2(0.06, 0.67), Vector2(0.17, 0.62),
		Vector2(0.2, 0.52), Vector2(0.17, 0.25), Vector2(0.19, 0.0), Vector2(0.0, 0.0),
	], top, Look.CLOTH, 0.0)
	canvas.turned(at, Vector3(0.0, 1.5, 0.0), [
		Vector2(0.0, 0.31), Vector2(0.06, 0.29), Vector2(0.083, 0.2),
		Vector2(0.06, 0.09), Vector2(0.045, 0.05), Vector2(0.05, 0.0),
	], SKIN, Look.PAINT, 0.5)
	canvas.obstruct(at, Vector3(0.0, 0.9, 0.0), Vector3(0.45, 1.8, 0.4))


## Umkleidekabine mit halb geschlossenem Vorhang.
static func cabin(canvas: InteriorCanvas, at: Transform3D, size: Vector3, curtain: Color) -> void:
	for side: float in [-1.0, 1.0] as Array[float]:
		canvas.box(
			at, Vector3(side * (size.x * 0.5 - 0.015), size.y * 0.5, 0.0), Vector3(0.03, size.y, size.z),
			Color(0.8, 0.79, 0.76)
		)
		canvas.obstruct(at, Vector3(side * (size.x * 0.5 - 0.02), size.y * 0.5, 0.0), Vector3(0.06, size.y, size.z))
	mirror(canvas, at.translated_local(Vector3(0.0, 0.0, -size.z * 0.5 + 0.02)), Vector2(0.55, 1.6))
	canvas.tube(
		at, Vector3(-size.x * 0.5, size.y - 0.06, size.z * 0.5), Vector3(size.x * 0.5, size.y - 0.06, size.z * 0.5),
		0.014, _CHROME
	)
	var share: float = canvas.random.randf_range(0.3, 0.95)
	var folds: int = 9
	for fold: int in folds:
		var x: float = -size.x * 0.5 + 0.03 + (size.x - 0.06) * share * (fold + 0.5) / folds
		canvas.tube(
			at, Vector3(x, 0.12, size.z * 0.5), Vector3(x, size.y - 0.07, size.z * 0.5), size.x * share / folds * 0.62,
			curtain, Look.CLOTH
		)
	if share > 0.6:
		canvas.obstruct(at, Vector3(0.0, size.y * 0.5, size.z * 0.5), Vector3(size.x, size.y, 0.08))


## Glatte helle Fläche im Rahmen.
static func mirror(canvas: InteriorCanvas, at: Transform3D, size: Vector2) -> void:
	canvas.box(
		at, Vector3(0.0, 0.35 + size.y * 0.5, 0.01), Vector3(size.x + 0.05, size.y + 0.05, 0.02), _DARK, Look.PAINT, 0.5,
		0
	)
	canvas.box(
		at, Vector3(0.0, 0.35 + size.y * 0.5, 0.023), Vector3(size.x, size.y, 0.004), Color(0.62, 0.68, 0.7), Look.PAINT,
		1.0, 0
	)


## Geldautomat oder Kontoauszugdrucker.
static func cash_machine(canvas: InteriorCanvas, at: Transform3D, accent: Color, title: String) -> void:
	const SIZE: Vector3 = Vector3(0.82, 1.72, 0.7)
	canvas.box(
		at, Vector3(0.0, SIZE.y * 0.5, -0.04), Vector3(SIZE.x, SIZE.y, SIZE.z - 0.08), Color(0.78, 0.79, 0.8), Look.PAINT,
		0.5
	)
	canvas.box(at, Vector3(0.0, 1.62, 0.3), Vector3(SIZE.x, 0.2, 0.08), accent, Look.PAINT, 0.5, 0)
	canvas.label(at, Vector3(0.0, 1.62, 0.345), title, 0.075, 0.7, Color.WHITE)
	canvas.box(at, Vector3(0.0, 0.45, 0.3), Vector3(SIZE.x, 0.9, 0.06), Color(0.55, 0.56, 0.58), Look.METAL, 0.5)
	var screen: Transform3D = at * Transform3D(Basis(Vector3.RIGHT, -0.3), Vector3(-0.08, 1.26, 0.31))
	canvas.box(screen, Vector3.ZERO, Vector3(0.44, 0.32, 0.03), _DARK, Look.PAINT, 0.6, 0)
	canvas.box(
		screen, Vector3(0.0, 0.0, 0.017), Vector3(0.38, 0.27, 0.004), accent.lerp(Color(0.3, 0.5, 0.7), 0.5), Look.SCREEN,
		0.7, 0
	)
	var shelf: Transform3D = at * Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(0.0, 0.96, 0.37))
	canvas.box(shelf, Vector3.ZERO, Vector3(SIZE.x, 0.04, 0.24), Color(0.5, 0.51, 0.53), Look.METAL, 0.6, 0)
	for key: int in 12:
		canvas.box(
			shelf, Vector3(-0.08 + (key % 3) * 0.034, 0.025, -0.05 + floori(key / 3.0) * 0.034),
			Vector3(0.026, 0.014, 0.026), Color(0.8, 0.8, 0.8), Look.METAL, 0.6
		)
	canvas.box(at, Vector3(0.28, 1.24, 0.31), Vector3(0.12, 0.03, 0.05), _DARK, Look.PAINT, 0.3, 0)
	canvas.box(at, Vector3(0.28, 1.27, 0.32), Vector3(0.1, 0.012, 0.03), Color(0.2, 0.8, 0.4), Look.GLOW, 0.0, 0)
	canvas.box(at, Vector3(0.24, 1.08, 0.31), Vector3(0.22, 0.03, 0.04), _DARK, Look.PAINT, 0.3, 0)
	canvas.obstruct(at, Vector3(0.0, SIZE.y * 0.5, 0.0), SIZE)


## Schreibtisch mit Bildschirm; der Platz dahinter liegt bei −z, Besucherstühle bei +z.
static func desk(canvas: InteriorCanvas, at: Transform3D, wood: Color, accent: Color, has_visitors: bool) -> void:
	Seating.table(canvas, at, Vector3(1.6, 0.74, 0.8), wood)
	canvas.box(at, Vector3(0.0, 0.45, 0.33), Vector3(1.48, 0.5, 0.02), wood * 0.9, Look.WOOD, 0.4, 0)
	canvas.box(at, Vector3(-0.35, 0.86, 0.1), Vector3(0.05, 0.24, 0.05), _DARK)
	canvas.box(at, Vector3(-0.35, 1.05, 0.1), Vector3(0.56, 0.34, 0.03), _DARK, Look.PAINT, 0.5, 0)
	canvas.box(at, Vector3(-0.35, 1.05, 0.083), Vector3(0.53, 0.31, 0.004), Color(0.2, 0.32, 0.45), Look.SCREEN, 0.7, 0)
	canvas.box(at, Vector3(-0.35, 0.75, -0.17), Vector3(0.44, 0.02, 0.15), _DARK, Look.PAINT, 0.3)
	canvas.box(at, Vector3(0.35, 0.755, -0.05), Vector3(0.22, 0.03, 0.3), Color(0.92, 0.92, 0.9), Look.PAINT, 0.1)
	canvas.box(at, Vector3(0.62, 0.78, 0.1), Vector3(0.18, 0.07, 0.2), _DARK, Look.PAINT, 0.4)
	office_chair(canvas, at * Transform3D(Basis(), Vector3(-0.2, 0.0, -0.75)), accent)
	if has_visitors:
		for x: float in [-0.4, 0.4] as Array[float]:
			Seating.stacking_chair(canvas, at * Transform3D(Basis(Vector3.UP, PI + x * 0.4), Vector3(x, 0.0, 0.85)), accent)


static func office_chair(canvas: InteriorCanvas, at: Transform3D, color: Color) -> void:
	for leg: int in 5:
		var turn: float = TAU * leg / 5.0
		canvas.tube(at, Vector3(0.0, 0.09, 0.0), Vector3(cos(turn) * 0.28, 0.05, sin(turn) * 0.28), 0.018, _DARK)
	canvas.tube(at, Vector3(0.0, 0.09, 0.0), Vector3(0.0, 0.45, 0.0), 0.025, _DARK)
	canvas.box(at, Vector3(0.0, 0.47, 0.0), Vector3(0.47, 0.07, 0.46), color, Look.CLOTH, 0.0, 0)
	canvas.box(
		at * Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0.0, 0.8, -0.24)), Vector3.ZERO, Vector3(0.43, 0.52, 0.05),
		color, Look.CLOTH, 0.0, 0
	)


## Aktenschrank mit Ordnern.
static func files(canvas: InteriorCanvas, at: Transform3D, size: Vector3, wood: Color) -> void:
	Shelving.rack(canvas, at, size, maxi(2, roundi(size.y / 0.38)), Assortment.Topic.BOOKS, wood, wood * 1.05, Look.WOOD)


## Friseurplatz: Spiegel an der Wand, Ablage und Stuhl davor.
static func hair_station(canvas: InteriorCanvas, at: Transform3D, accent: Color) -> void:
	mirror(canvas, at.translated_local(Vector3(0.0, 0.45, -0.75)), Vector2(0.75, 1.15))
	canvas.box(at, Vector3(0.0, 0.76, -0.6), Vector3(0.95, 0.04, 0.3), Color(0.25, 0.25, 0.26), Look.PAINT, 0.7, 0)
	Shelving.fill(canvas, at, Vector3(-0.42, 0.78, -0.56), 0.84, 0.14, 0.24, Assortment.Topic.COSMETIC)
	var seat: Transform3D = at.translated_local(Vector3(0.0, 0.0, 0.25))
	canvas.turned(
		seat, Vector3.ZERO, [Vector2(0.0, 0.05), Vector2(0.28, 0.03), Vector2(0.28, 0.0)], _CHROME, Look.METAL, 0.8
	)
	canvas.tube(seat, Vector3(0.0, 0.04, 0.0), Vector3(0.0, 0.45, 0.0), 0.04, _CHROME)
	canvas.box(seat, Vector3(0.0, 0.5, 0.0), Vector3(0.52, 0.12, 0.52), accent, Look.CLOTH, 0.0, 0)
	canvas.box(seat, Vector3(0.0, 0.82, 0.25), Vector3(0.5, 0.55, 0.09), accent, Look.CLOTH, 0.0, 0)
	for side: float in [-1.0, 1.0] as Array[float]:
		canvas.box(seat, Vector3(side * 0.29, 0.68, 0.0), Vector3(0.06, 0.05, 0.42), _DARK, Look.PAINT, 0.5, 0)
	canvas.obstruct(seat, Vector3(0.0, 0.5, 0.0), Vector3(0.6, 1.0, 0.6))
