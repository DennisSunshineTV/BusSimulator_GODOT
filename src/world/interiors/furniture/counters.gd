class_name Counters
extends RefCounted
## Theken, Kassen und was darauf steht. Die Kundschaft steht bei +z.

const Look := InteriorCanvas.Look
const _TOP: Color = Color(0.72, 0.7, 0.66)
const _DARK: Color = Color(0.13, 0.135, 0.14)


## Schlichte Theke; [param size] sind Breite, Höhe und Tiefe.
static func counter(
	canvas: InteriorCanvas, at: Transform3D, size: Vector3, front: Color,
	look: InteriorCanvas.Look = InteriorCanvas.Look.PAINT,
	top: Color = _TOP
) -> void:
	canvas.box(at, Vector3(0.0, 0.05, -0.03), Vector3(size.x - 0.06, 0.1, size.z - 0.1), _DARK)
	canvas.box(
		at, Vector3(0.0, (size.y + 0.1) * 0.5 - 0.02, 0.0), Vector3(size.x, size.y - 0.14, size.z - 0.04), front, look,
		0.4
	)
	canvas.box(at, Vector3(0.0, size.y - 0.02, 0.0), Vector3(size.x + 0.03, 0.04, size.z + 0.03), top, Look.PAINT, 0.7, 0)
	canvas.obstruct(at, Vector3(0.0, size.y * 0.5, 0.0), size)


## Kasse mit Bildschirm zum Bediener und Kartenleser zur Kundschaft; steht auf der Platte.
static func till(canvas: InteriorCanvas, at: Transform3D, on: Vector3) -> void:
	canvas.box(at, on + Vector3(0.0, 0.05, 0.0), Vector3(0.4, 0.1, 0.36), _DARK)
	canvas.box(at, on + Vector3(0.0, 0.17, 0.03), Vector3(0.04, 0.16, 0.04), _DARK)
	var tilted: Transform3D = at * Transform3D(Basis(Vector3.RIGHT, 0.25), on + Vector3(0.0, 0.33, 0.02))
	canvas.box(tilted, Vector3.ZERO, Vector3(0.36, 0.26, 0.03), _DARK, Look.PAINT, 0.5, 0)
	canvas.box(tilted, Vector3(0.0, 0.0, -0.017), Vector3(0.33, 0.23, 0.004), Color(0.16, 0.3, 0.42), Look.SCREEN, 0.7, 0)
	canvas.box(at, on + Vector3(0.12, 0.22, 0.1), Vector3(0.12, 0.05, 0.02), Color(0.1, 0.3, 0.18), Look.SCREEN, 0.5, 0)
	var reader: Transform3D = at * Transform3D(Basis(Vector3.RIGHT, 0.5), on + Vector3(-0.34, 0.09, 0.14))
	canvas.box(reader, Vector3.ZERO, Vector3(0.085, 0.03, 0.17), _DARK, Look.PAINT, 0.5, 0)
	canvas.box(
		reader, Vector3(0.0, 0.016, -0.045), Vector3(0.065, 0.003, 0.05), Color(0.3, 0.42, 0.45), Look.SCREEN, 0.5, 0
	)


## Supermarktkasse mit Laufband. Die Kundschaft geht bei +x vorbei, das Band läuft nach −z.
static func checkout(canvas: InteriorCanvas, at: Transform3D, number: int, accent: Color, is_open: bool) -> void:
	const BODY: Color = Color(0.78, 0.78, 0.77)
	canvas.box(at, Vector3(0.0, 0.42, 0.55), Vector3(0.62, 0.84, 1.7), BODY, Look.PAINT, 0.4)
	canvas.box(at, Vector3(0.0, 0.86, 0.55), Vector3(0.46, 0.03, 1.66), _DARK, Look.CLOTH, 0.0, 0)
	for side: float in [-1.0, 1.0] as Array[float]:
		canvas.box(
			at, Vector3(side * 0.27, 0.875, 0.55), Vector3(0.08, 0.05, 1.7), Color(0.7, 0.71, 0.72), Look.METAL, 0.6, 0
		)
	canvas.box(at, Vector3(0.31, 0.5, 0.55), Vector3(0.012, 0.3, 1.7), accent, Look.PAINT, 0.4, 0)
	canvas.box(at, Vector3(0.12, 0.42, -0.75), Vector3(0.38, 0.84, 0.9), BODY, Look.PAINT, 0.4)
	canvas.box(at, Vector3(0.12, 0.85, -0.75), Vector3(0.4, 0.03, 0.92), Color(0.7, 0.71, 0.72), Look.METAL, 0.7, 0)
	canvas.box(at, Vector3(0.12, 0.869, -0.5), Vector3(0.24, 0.006, 0.3), Color(0.05, 0.05, 0.06), Look.PAINT, 0.9, 0)
	till(canvas, at * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.1, 0.0, -0.95)), Vector3(0.0, 0.865, 0.0))
	canvas.pane(at, Vector3(0.3, 1.25, -0.6), Vector3(0.012, 0.7, 1.1))
	# Bargeld und Kleinkram vor der Kasse.
	Shelving.rack(
		canvas, at.translated_local(Vector3(0.0, 0.0, 1.6)), Vector3(0.6, 1.25, 0.32), 4, Assortment.Topic.SWEETS
	)
	canvas.tube(at, Vector3(-0.28, 0.86, -0.2), Vector3(-0.28, 2.25, -0.2), 0.02, Color(0.7, 0.71, 0.72))
	canvas.box(
		at, Vector3(-0.28, 2.32, -0.2), Vector3(0.3, 0.3, 0.09),
		Color(0.95, 0.94, 0.9) if is_open else Color(0.35, 0.35, 0.36), Look.GLOW if is_open else Look.PAINT, 0.3, 0
	)
	canvas.label(at, Vector3(-0.28, 2.32, -0.15), str(number), 0.17, 0.26, accent * 0.7)
	canvas.label(
		at * Transform3D(Basis(Vector3.UP, PI), Vector3(-0.28, 2.32, -0.25)), Vector3.ZERO, str(number), 0.17, 0.26,
		accent * 0.7
	)
	canvas.obstruct(at, Vector3(0.0, 0.45, 0.13), Vector3(0.66, 0.9, 2.6))
	canvas.box(at, Vector3(-0.42, 0.5, -0.75), Vector3(0.4, 0.05, 0.4), _DARK, Look.CLOTH, 0.0, 0)
	canvas.tube(at, Vector3(-0.42, 0.0, -0.75), Vector3(-0.42, 0.5, -0.75), 0.03, Color(0.4, 0.4, 0.42))


## Verkaufstheke mit gebogener Glashaube und Auslage auf zwei Böden.
static func vitrine(canvas: InteriorCanvas, at: Transform3D, width: float, front: Color, has_meat: bool) -> void:
	const HEIGHT: float = 1.32
	canvas.box(at, Vector3(0.0, 0.05, -0.03), Vector3(width - 0.06, 0.1, 0.7), _DARK)
	canvas.box(
		at, Vector3(0.0, 0.42, 0.0), Vector3(width, 0.66, 0.8), front, Look.WOOD if not has_meat else Look.PAINT, 0.4
	)
	canvas.box(at, Vector3(0.0, 0.765, 0.0), Vector3(width, 0.03, 0.8), Color(0.88, 0.88, 0.86), Look.PAINT, 0.6, 0)
	canvas.box(at, Vector3(0.0, HEIGHT, -0.12), Vector3(width, 0.035, 0.5), _TOP, Look.PAINT, 0.7, 0)
	canvas.box(
		at, Vector3(0.0, 1.05, -0.12), Vector3(width - 0.05, 0.012, 0.42), Color(0.8, 0.85, 0.86), Look.PAINT, 0.8, 0
	)
	canvas.box(
		at, Vector3(0.0, HEIGHT - 0.03, 0.1), Vector3(width - 0.05, 0.02, 0.03), Color(1.0, 0.9, 0.75), Look.GLOW, 0.0, 0
	)
	for side: float in [-1.0, 1.0] as Array[float]:
		canvas.box(
			at, Vector3(side * (width * 0.5 - 0.012), 1.04, -0.05), Vector3(0.024, 0.56, 0.66), Color(0.66, 0.67, 0.68),
			Look.METAL, 0.6, 0
		)
	var glass: Transform3D = at * Transform3D(Basis(Vector3.RIGHT, -0.42), Vector3(0.0, 1.05, 0.26))
	canvas.pane(glass, Vector3.ZERO, Vector3(width - 0.03, 0.6, 0.012))
	if has_meat:
		_lay_meat(canvas, at, width)
	else:
		_lay_pastry(canvas, at, width)
	canvas.obstruct(at, Vector3(0.0, HEIGHT * 0.5, 0.0), Vector3(width, HEIGHT, 0.82))


static func _lay_pastry(canvas: InteriorCanvas, at: Transform3D, width: float) -> void:
	const TRAY: float = 0.42
	const TOPPINGS: PackedColorArray = [
		Color(0.92, 0.9, 0.84), Color(0.3, 0.16, 0.08), Color(0.72, 0.15, 0.16),
		Color(0.85, 0.65, 0.25), Color(0.62, 0.4, 0.2),
	]
	var trays: int = floori((width - 0.08) / TRAY)
	for tray: int in trays:
		var x: float = (tray - (trays - 1) * 0.5) * TRAY
		for level: int in 2:
			var y: float = 0.785 + level * 0.275
			var depth: float = 0.6 if level == 0 else 0.38
			var z: float = 0.0 if level == 0 else -0.13
			canvas.box(at, Vector3(x, y, z), Vector3(TRAY - 0.03, 0.012, depth), Color(0.3, 0.3, 0.31), Look.METAL, 0.5, 0)
			var is_cake: bool = canvas.random.randf() < 0.45
			var tone: Color = canvas.pick(TOPPINGS) if is_cake else canvas.pick(Assortment.crust())
			var across: int = 4
			var along: int = roundi(depth / 0.11)
			for column: int in across:
				for row: int in along:
					if canvas.random.randf() < 0.1:
						continue
					var place: Transform3D = Transform3D(
						Basis(Vector3.UP, canvas.random.randf_range(-0.3, 0.3)),
						Vector3(x + (column - 1.5) * 0.094, y + 0.007, z + (row - (along - 1) * 0.5) * 0.11)
					)
					if is_cake:
						canvas.goods.add(Goods.Form.BOX, at * place, Vector3(0.075, 0.06, 0.085), tone, tone * 0.7, 0.9)
					else:
						canvas.goods.add(
							Goods.Form.LOAF, at * place, Vector3(0.088, 0.055, 0.075), tone, Color(0.85, 0.75, 0.58),
							canvas.random.randf()
						)
		canvas.box(at, Vector3(x, 0.83, 0.335), Vector3(0.11, 0.05, 0.004), Color(0.95, 0.94, 0.88), Look.PAINT, 0.2, 0)


static func _lay_meat(canvas: InteriorCanvas, at: Transform3D, width: float) -> void:
	const CUTS: PackedColorArray = [
		Color(0.62, 0.16, 0.14), Color(0.8, 0.45, 0.4), Color(0.5, 0.12, 0.1),
		Color(0.86, 0.62, 0.52), Color(0.45, 0.2, 0.13),
	]
	var trays: int = floori((width - 0.08) / 0.3)
	for tray: int in trays:
		var x: float = (tray - (trays - 1) * 0.5) * 0.3
		var tone: Color = canvas.pick(CUTS)
		canvas.box(at, Vector3(x, 0.785, 0.0), Vector3(0.27, 0.016, 0.6), Color(0.86, 0.87, 0.87), Look.METAL, 0.6, 0)
		for piece: int in 10:
			var place: Vector3 = Vector3(x + (piece % 2 - 0.5) * 0.125, 0.793, (floori(piece / 2.0) - 2.0) * 0.115)
			canvas.goods.add(
				Goods.Form.LOAF, at * Transform3D(Basis(Vector3.UP, canvas.random.randf_range(-0.2, 0.2)), place),
				Vector3(
					0.12, canvas.random.randf_range(0.03, 0.06), 0.1
				), tone * canvas.random.randf_range(0.9, 1.1), Color(0.9, 0.8, 0.74), 0.3
			)


## Brotregal an der Wand hinter der Theke.
static func bread_wall(canvas: InteriorCanvas, at: Transform3D, width: float, wood: Color) -> void:
	const DEPTH: float = 0.4
	canvas.box(at, Vector3(0.0, 0.44, 0.0), Vector3(width, 0.88, DEPTH), wood * 0.9, Look.WOOD, 0.3)
	canvas.box(at, Vector3(0.0, 0.895, 0.02), Vector3(width, 0.03, DEPTH + 0.04), _TOP, Look.PAINT, 0.6, 0)
	canvas.box(at, Vector3(0.0, 1.55, -DEPTH * 0.5 + 0.01), Vector3(width, 1.3, 0.02), wood * 0.75, Look.WOOD)
	for level: int in 3:
		var y: float = 0.93 + level * 0.4
		if level > 0:
			canvas.box(at, Vector3(0.0, y - 0.012, -0.02), Vector3(width, 0.024, DEPTH - 0.04), wood, Look.WOOD, 0.3, 0)
			canvas.box(at, Vector3(0.0, y + 0.03, DEPTH * 0.5 - 0.03), Vector3(width, 0.03, 0.012), wood, Look.WOOD, 0.3, 0)
		Shelving.fill(
			canvas, at, Vector3(-width * 0.5 + 0.05, y, 0.13), width - 0.1, 0.3, 0.3, Assortment.Topic.BREAD,
			0.8 + 0.1 * level
		)
	canvas.obstruct(at, Vector3(0.0, 1.1, 0.0), Vector3(width, 2.2, DEPTH))


## Kaffeevollautomat; steht auf einer Platte in Höhe [param y].
static func coffee_machine(canvas: InteriorCanvas, at: Transform3D, on: Vector3) -> void:
	canvas.box(at, on + Vector3(0.0, 0.3, 0.0), Vector3(0.42, 0.42, 0.4), Color(0.14, 0.14, 0.15), Look.PAINT, 0.7, 0)
	canvas.box(at, on + Vector3(0.0, 0.05, 0.03), Vector3(0.42, 0.1, 0.46), Color(0.6, 0.61, 0.62), Look.METAL, 0.7)
	canvas.box(at, on + Vector3(0.0, 0.4, 0.202), Vector3(0.24, 0.14, 0.006), Color(0.3, 0.2, 0.12), Look.SCREEN, 0.7, 0)
	canvas.tube(at, on + Vector3(0.0, 0.26, 0.2), on + Vector3(0.0, 0.18, 0.2), 0.025, Color(0.7, 0.71, 0.72))
	canvas.turned(
		at, on + Vector3(-0.1, 0.51, 0.0), [Vector2(0.1, 0.2), Vector2(0.075, 0.0)], Color(0.24, 0.13, 0.07), Look.PAINT,
		0.7
	)
	for cup: int in 3:
		canvas.turned(
			at, on + Vector3(0.05 + cup * 0.075, 0.51, 0.0), [Vector2(0.034, 0.07), Vector2(0.022, 0.0)],
			Color(0.92, 0.91, 0.88), Look.PAINT, 0.7
		)


## Beschriftete Tafel an der Wand mit einer Zeile je Eintrag.
static func board(
	canvas: InteriorCanvas, at: Transform3D, center: Vector3,
	size: Vector2, lines: PackedStringArray, color: Color, ink: Color
) -> void:
	canvas.box(at, center, Vector3(size.x, size.y, 0.03), color, Look.PAINT, 0.2, 0)
	var pitch: float = size.y / (lines.size() + 0.4)
	for index: int in lines.size():
		var y: float = center.y + size.y * 0.5 - pitch * (index + 0.7)
		canvas.label(at, Vector3(center.x, y, center.z + 0.02), lines[index], pitch * 0.5, size.x * 0.88, ink)
