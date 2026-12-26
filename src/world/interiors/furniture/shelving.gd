class_name Shelving
extends RefCounted
## Regale, Kühlmöbel und Aufsteller samt Waren. Vorderseite ist +z, der Ursprung liegt in der Mitte
## der Grundfläche.

const Look := InteriorCanvas.Look
const _STEEL: Color = Color(0.82, 0.82, 0.8)
const _DARK: Color = Color(0.2, 0.21, 0.22)


## Stellt Waren auf ein Brett: von [param left] nach rechts, Vorderkante bei [param front].
static func fill(
	canvas: InteriorCanvas, at: Transform3D, left: Vector3, width: float, depth: float, clear: float,
	topic: Assortment.Topic, light: float = 1.0
) -> void:
	const GAP: float = 0.006
	const SOLD_OUT: float = 0.035
	var items: Array[Assortment.Item] = Assortment.of(topic)
	var random: RandomNumberGenerator = canvas.random
	var x: float = 0.0
	while x < width - 0.03:
		var item: Assortment.Item = items[random.randi() % items.size()]
		var size: Vector3 = item.size * random.randf_range(0.88, 1.12)
		size *= minf(1.0, clear * 0.93 / size.y)
		size.z = minf(size.z, depth * 0.95)
		if x + size.x > width:
			return
		var color: Color = canvas.pick(item.colors)
		var accent: Color = canvas.pick(Assortment.bright())
		var print_seed: float = random.randf()
		for _facing: int in random.randi_range(2, 5):
			if x + size.x > width:
				break
			if random.randf() > SOLD_OUT:
				var place: Transform3D = Transform3D(
					Basis(Vector3.UP, random.randf_range(-0.05, 0.05)),
					left + Vector3(x + size.x * 0.5, 0.0, -size.z * 0.5 - random.randf() * 0.03)
				)
				canvas.goods.add(item.form, at * place, size, color * light, accent * light, print_seed)
			x += size.x + GAP
		x += random.randf_range(0.0, 0.02)


## Offenes Regal, eine Seite.
static func rack(
	canvas: InteriorCanvas, at: Transform3D, size: Vector3, levels: int, topic: Assortment.Topic, color: Color = _STEEL,
	rail: Color = Color(0.93, 0.93, 0.9), look: InteriorCanvas.Look = InteriorCanvas.Look.PAINT
) -> void:
	const BASE: float = 0.14
	const BOARD: float = 0.03
	var half: Vector3 = size * 0.5
	canvas.box(at, Vector3(0.0, half.y, -half.z + 0.015), Vector3(size.x, size.y, 0.03), color * 0.92, look)
	canvas.box(at, Vector3(0.0, BASE * 0.5, 0.0), Vector3(size.x, BASE, size.z), color * 0.75, look)
	for side: float in [-1.0, 1.0] as Array[float]:
		canvas.box(
			at, Vector3(side * (half.x - 0.012), half.y, 0.0), Vector3(0.024, size.y, size.z * 0.98), color * 0.9, look
		)
	var pitch: float = (size.y - BASE) / levels
	for level: int in levels:
		var y: float = BASE + pitch * level
		var reach: float = size.z * (1.0 if level == 0 else 0.86)
		if level > 0:
			canvas.box(
				at, Vector3(0.0, y - BOARD * 0.5, -half.z + reach * 0.5), Vector3(size.x - 0.05, BOARD, reach), color, look,
				0.3, 0
			)
		canvas.box(
			at, Vector3(
				0.0, y - 0.02, -half.z + reach + 0.006
			), Vector3(size.x - 0.05, 0.042, 0.012), rail, InteriorCanvas.Look.PAINT, 0.4, 0
		)
		# Die unteren Böden liegen im Schatten der oberen.
		var light: float = lerpf(0.66, 1.0, (level + 1.0) / levels)
		fill(
			canvas, at, Vector3(-half.x + 0.035, y, -half.z + reach - 0.02), size.x - 0.07, reach - 0.06, pitch - BOARD - 0.02,
			topic, light
		)
	canvas.obstruct(at, Vector3(0.0, half.y, 0.0), size)


## Regal in der Raummitte mit zwei Seiten.
static func gondola(
	canvas: InteriorCanvas, at: Transform3D, size: Vector3, levels: int, front: Assortment.Topic, back: Assortment.Topic,
	color: Color = _STEEL
) -> void:
	var part: Vector3 = Vector3(size.x, size.y, size.z * 0.5)
	rack(canvas, at.translated_local(Vector3(0.0, 0.0, size.z * 0.25)), part, levels, front, color)
	rack(
		canvas, at * Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, -size.z * 0.25)), part, levels, back, color
	)


## Kühlregal hinter Glastüren.
static func cooler(canvas: InteriorCanvas, at: Transform3D, size: Vector3, topic: Assortment.Topic) -> void:
	const LEVELS: int = 5
	const BASE: float = 0.22
	const TOP: float = 0.24
	var half: Vector3 = size * 0.5
	var inner: float = size.y - BASE - TOP
	canvas.box(at, Vector3(0.0, half.y, -half.z + 0.03), Vector3(size.x, size.y, 0.06), Color(0.9, 0.91, 0.92))
	for side: float in [-1.0, 1.0] as Array[float]:
		canvas.box(at, Vector3(side * (half.x - 0.02), half.y, 0.0), Vector3(0.04, size.y, size.z), _DARK)
	canvas.box(at, Vector3(0.0, BASE * 0.5, 0.0), Vector3(size.x, BASE, size.z), _DARK)
	canvas.box(at, Vector3(0.0, size.y - TOP * 0.5, 0.0), Vector3(size.x, TOP, size.z), _DARK, Look.PAINT, 0.4, 0)
	canvas.box(
		at, Vector3(0.0, size.y - TOP - 0.015, half.z - 0.12), Vector3(size.x - 0.1, 0.02, 0.05), Color(0.95, 0.98, 1.0),
		Look.GLOW, 0.0, 0
	)
	var pitch: float = inner / LEVELS
	for level: int in LEVELS:
		var y: float = BASE + pitch * level
		if level > 0:
			canvas.box(
				at, Vector3(0.0, y - 0.01, -0.05), Vector3(size.x - 0.08, 0.02, size.z - 0.16), Color(0.86, 0.88, 0.9),
				Look.PAINT, 0.5, 0
			)
			canvas.box(
				at, Vector3(0.0, y - 0.01, half.z - 0.125), Vector3(size.x - 0.08, 0.036, 0.01), Color(0.95, 0.95, 0.93),
				Look.PAINT, 0.4, 0
			)
		fill(canvas, at, Vector3(-half.x + 0.05, y, half.z - 0.15), size.x - 0.1, size.z - 0.25, pitch - 0.045, topic, 1.1)
	var doors: int = maxi(1, roundi(size.x / 0.75))
	for index: int in doors:
		var part: Transform3D = at.translated_local(Vector3(-half.x + size.x * (index + 0.5) / doors, BASE, 0.0))
		RoomShell.add_frame(canvas, part, size.x / doors - 0.012, inner, 5.0, _DARK, 0.035, half.z - 0.03)
		canvas.tube(
			part, Vector3(size.x / doors * 0.5 - 0.06, inner * 0.35, half.z + 0.03),
			Vector3(size.x / doors * 0.5 - 0.06, inner * 0.65, half.z + 0.03), 0.011, Color(0.7, 0.7, 0.7)
		)
	canvas.obstruct(at, Vector3(0.0, half.y, 0.0), size)


## Tiefkühltruhe mit Glasdeckel.
static func freezer(canvas: InteriorCanvas, at: Transform3D, size: Vector3) -> void:
	var half: Vector3 = size * 0.5
	const WALL: float = 0.07
	for side: float in [-1.0, 1.0] as Array[float]:
		canvas.box(
			at, Vector3(side * (half.x - WALL * 0.5), half.y, 0.0), Vector3(WALL, size.y, size.z), Color(0.9, 0.91, 0.92),
			Look.PAINT, 0.5
		)
		canvas.box(
			at, Vector3(0.0, half.y, side * (half.z - WALL * 0.5)), Vector3(size.x, size.y, WALL), Color(0.9, 0.91, 0.92),
			Look.PAINT, 0.5
		)
	canvas.box(at, Vector3(0.0, 0.16, 0.0), Vector3(size.x, 0.32, size.z - 0.1), Color(0.8, 0.82, 0.84))
	canvas.box(at, Vector3(0.0, 0.05, 0.0), Vector3(size.x + 0.01, 0.1, size.z + 0.01), _DARK)
	for row: int in 3:
		var z: float = half.z - WALL - 0.02 - (size.z - WALL * 2.0) * row / 3.0
		fill(
			canvas, at, Vector3(-half.x + WALL + 0.02, 0.34, z), size.x - WALL * 2.0 - 0.04, 0.26, size.y - 0.4,
			Assortment.Topic.FROZEN, 0.95
		)
	canvas.pane(at, Vector3(0.0, size.y + 0.01, 0.0), Vector3(size.x - 0.05, 0.012, size.z - 0.05))
	for side: float in [-1.0, 1.0] as Array[float]:
		canvas.box(
			at, Vector3(0.0, size.y + 0.012, side * (half.z - 0.03)), Vector3(size.x, 0.03, 0.05), _DARK, Look.PAINT, 0.5, 0
		)
	canvas.obstruct(at, Vector3(0.0, half.y, 0.0), size)


## Schräge Auslage mit Obst und Gemüse in Kisten.
static func produce(canvas: InteriorCanvas, at: Transform3D, size: Vector3) -> void:
	const FRUIT: PackedColorArray = [
		Color(0.75, 0.13, 0.08), Color(0.95, 0.5, 0.06),
		Color(0.93, 0.8, 0.15), Color(0.42, 0.6, 0.16), Color(0.55, 0.36, 0.2),
		Color(0.25, 0.42, 0.13), Color(0.42, 0.12, 0.25), Color(0.85, 0.35, 0.12), Color(0.88, 0.85, 0.72),
	]
	const CRATE: float = 0.4
	var half: Vector3 = size * 0.5
	canvas.box(at, Vector3(0.0, 0.3, -0.04), Vector3(size.x, 0.6, size.z - 0.12), Color(0.3, 0.42, 0.22))
	var columns: int = maxi(1, floori(size.x / CRATE))
	for tier: int in 2:
		var tilt: Transform3D = Transform3D(
			Basis(Vector3.RIGHT, 0.36), Vector3(0.0, 0.66 + tier * 0.21, half.z * 0.48 - tier * size.z * 0.46)
		)
		for column: int in columns:
			var tray: Transform3D = at * tilt.translated_local(Vector3(-half.x + size.x * (column + 0.5) / columns, 0.0, 0.0))
			var width: float = size.x / columns - 0.015
			var depth: float = size.z * 0.48
			canvas.box(tray, Vector3.ZERO, Vector3(width, 0.03, depth), Color(0.24, 0.34, 0.2), Look.PAINT, 0.2, 0)
			for side: float in [-1.0, 1.0] as Array[float]:
				canvas.box(
					tray, Vector3(side * width * 0.5, 0.05, 0.0), Vector3(0.014, 0.11, depth), Color(0.2, 0.3, 0.17), Look.PAINT,
					0.2, 0
				)
				canvas.box(
					tray, Vector3(0.0, 0.05, side * depth * 0.5), Vector3(width, 0.11, 0.014), Color(0.2, 0.3, 0.17), Look.PAINT,
					0.2, 0
				)
			_heap(canvas, tray, Vector2(width, depth), canvas.pick(FRUIT))
			canvas.box(
				tray, Vector3(0.0, 0.13, -depth * 0.5), Vector3(0.12, 0.08, 0.006), Color(0.95, 0.94, 0.88), Look.PAINT, 0.2, 0
			)
	canvas.obstruct(at, Vector3(0.0, 0.5, 0.0), Vector3(size.x, 1.0, size.z))


static func _heap(canvas: InteriorCanvas, tray: Transform3D, size: Vector2, color: Color) -> void:
	var ball: float = canvas.random.randf_range(0.07, 0.1)
	var stretch: float = 1.7 if canvas.random.randf() < 0.3 else 1.0
	for layer: int in 2:
		var columns: int = floori((size.x - 0.03) / (ball * stretch)) - layer
		var rows: int = floori((size.y - 0.03) / ball) - layer
		for column: int in columns:
			for row: int in rows:
				var place: Vector3 = Vector3(
					(column - (columns - 1) * 0.5) * ball * stretch, 0.01 + layer * ball * 0.7, (row - (rows - 1) * 0.5) * ball
				)
				var tone: Color = color * canvas.random.randf_range(0.82, 1.1)
				canvas.goods.add(
					Goods.Form.BALL, tray * Transform3D(Basis(Vector3.UP, canvas.random.randf() * 0.4), place),
					Vector3(ball * stretch, ball, ball), tone, tone, 0.0
				)


## Gestapelte Getränkekästen.
static func crates(canvas: InteriorCanvas, at: Transform3D, columns: int, rows: int, most: int) -> void:
	const COLORS: PackedColorArray = [
		Color(0.62, 0.1, 0.09), Color(0.1, 0.3, 0.17), Color(0.13, 0.25, 0.5),
		Color(0.8, 0.62, 0.1), Color(0.35, 0.2, 0.12), Color(0.5, 0.52, 0.55),
	]
	const SIZE: Vector3 = Vector3(0.4, 0.29, 0.3)
	for column: int in columns:
		var color: Color = canvas.pick(COLORS)
		var accent: Color = canvas.pick(Assortment.bright())
		var high: int = canvas.random.randi_range(maxi(1, most - 2), most)
		for row: int in rows:
			var foot: Vector3 = Vector3((column - (columns - 1) * 0.5) * 0.42, 0.0, (row - (rows - 1) * 0.5) * 0.32)
			for level: int in high:
				var place: Transform3D = Transform3D(
					Basis(Vector3.UP, canvas.random.randf_range(-0.03, 0.03)), foot + Vector3.UP * level * SIZE.y
				)
				canvas.goods.add(
					Goods.Form.CRATE, at * place, SIZE, color * (0.75 + 0.25 * level / most), accent, canvas.random.randf()
				)
			for bottle: int in 12:
				var spot: Vector3 = foot + Vector3(
					(bottle % 4 - 1.5) * 0.09, high * SIZE.y - 0.21, (floori(bottle / 4.0) - 1.0) * 0.09
				)
				canvas.goods.add(
					Goods.Form.BOTTLE, at * Transform3D(Basis(), spot), Vector3(0.075, 0.27, 0.075), Color(0.3, 0.17, 0.07),
					accent, 0.4
				)
	var size: Vector3 = Vector3(columns * 0.42, most * SIZE.y, rows * 0.32)
	canvas.obstruct(at, Vector3(0.0, size.y * 0.5, 0.0), size)


## Aktionsware auf einer Palette.
static func pallet(canvas: InteriorCanvas, at: Transform3D, topic: Assortment.Topic) -> void:
	const SIZE: Vector2 = Vector2(1.2, 0.8)
	for board: int in 5:
		canvas.box(
			at, Vector3((board - 2) * 0.27, 0.12, 0.0), Vector3(0.12, 0.025, SIZE.y), Color(0.62, 0.48, 0.3), Look.WOOD, 0.1,
			0
		)
	for beam: int in 3:
		canvas.box(
			at, Vector3(0.0, 0.055, (beam - 1) * 0.35), Vector3(SIZE.x, 0.1, 0.09), Color(0.52, 0.4, 0.25), Look.WOOD, 0.1
		)
	var tone: Color = canvas.pick(Assortment.bright())
	for layer: int in 2:
		var y: float = 0.133 + layer * 0.34
		canvas.box(
			at, Vector3(0.0, y + 0.05, 0.0), Vector3(SIZE.x - 0.04, 0.1, SIZE.y - 0.04),
			tone.lerp(Color(0.7, 0.56, 0.38), 0.6)
		)
		for face: Vector2 in [Vector2(0.0, 1.0), Vector2(PI, 1.0)] as Array[Vector2]:
			var side: Transform3D = at * Transform3D(Basis(Vector3.UP, face.x), Vector3.ZERO)
			fill(canvas, side, Vector3(-SIZE.x * 0.5 + 0.04, y + 0.1, SIZE.y * 0.5 - 0.03), SIZE.x - 0.08, 0.3, 0.25, topic)
	canvas.obstruct(at, Vector3(0.0, 0.42, 0.0), Vector3(SIZE.x, 0.84, SIZE.y))
