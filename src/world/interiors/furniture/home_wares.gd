class_name HomeWares
extends RefCounted
## Ausstellungsstücke für Möbelhaus, Küchenstudio, Bettenladen und Bad. Vorderseite ist +z.

const Look := InteriorCanvas.Look
const _DARK: Color = Color(0.12, 0.12, 0.13)
const _WHITE: Color = Color(0.9, 0.9, 0.88)
const _CHROME: Color = Color(0.68, 0.69, 0.7)
const _WOODS: PackedColorArray = [
	Color(0.62, 0.47, 0.31), Color(0.42, 0.29, 0.19), Color(0.75, 0.63, 0.46), Color(0.86, 0.85, 0.82),
]
const _STONES: PackedColorArray = [
	Color(0.82, 0.8, 0.76), Color(0.55, 0.54, 0.52), Color(0.3, 0.3, 0.31), Color(0.68, 0.58, 0.46), Color(0.5, 0.58, 0.6),
	Color(0.62, 0.4, 0.3),
]


static func any_wood(canvas: InteriorCanvas) -> Color:
	return canvas.pick(_WOODS)


## Bett mit dem Kopfende hinten; belegt [param width] × 2,15 m.
static func bed(canvas: InteriorCanvas, at: Transform3D, width: float) -> void:
	const LENGTH: float = 2.1
	var wood: Color = any_wood(canvas)
	var cover: Color = canvas.pick(Assortment.fabric())
	canvas.box(at, Vector3(0.0, 0.2, 0.0), Vector3(width, 0.24, LENGTH), wood, Look.WOOD, 0.35, 0)
	canvas.box(at, Vector3(0.0, 0.55, -LENGTH * 0.5 + 0.03), Vector3(width + 0.06, 1.1, 0.07), wood, Look.WOOD, 0.35)
	canvas.box(at, Vector3(0.0, 0.42, 0.02), Vector3(width - 0.08, 0.22, LENGTH - 0.1), _WHITE, Look.CLOTH, 0.0)
	canvas.box(at, Vector3(0.0, 0.56, 0.32), Vector3(width + 0.02, 0.1, LENGTH - 0.72), cover, Look.CLOTH, 0.0)
	canvas.box(at, Vector3(0.0, 0.575, -0.34), Vector3(width + 0.02, 0.1, 0.24), cover.lerp(_WHITE, 0.6), Look.CLOTH, 0.0)
	var pillows: int = 2 if width > 1.3 else 1
	for pillow: int in pillows:
		var x: float = (pillow - (pillows - 1) * 0.5) * width * 0.48
		var tilted: Transform3D = at * Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(x, 0.64, -0.74))
		ShapeKit.rounded_box(canvas.solid, tilted, Vector3(minf(0.7, width * 0.44), 0.17, 0.42), 0.07, _WHITE, 3)
		canvas.finish(Look.CLOTH, 0.0)
	for x: float in [-1.0, 1.0] as Array[float]:
		canvas.box(at, Vector3(x * (width * 0.5 - 0.1), 0.05, LENGTH * 0.5 - 0.1), Vector3(0.08, 0.1, 0.08), wood * 0.7)
	canvas.obstruct(at, Vector3(0.0, 0.4, 0.0), Vector3(width + 0.06, 0.8, LENGTH))


## Kleiderschrank mit Türen; Tiefe 0,6 m.
static func wardrobe(canvas: InteriorCanvas, at: Transform3D, width: float, height: float) -> void:
	const DEPTH: float = 0.58
	var color: Color = any_wood(canvas)
	var mirrored: int = canvas.random.randi() % 3
	canvas.box(at, Vector3(0.0, height * 0.5, 0.0), Vector3(width, height, DEPTH), color, Look.WOOD, 0.4)
	var doors: int = maxi(2, roundi(width / 0.55))
	for door: int in doors:
		var x: float = (door - (doors - 1) * 0.5) * width / doors
		var is_mirror: bool = door % 3 == mirrored
		canvas.box(
			at, Vector3(x, height * 0.5 + 0.03, DEPTH * 0.5 + 0.01), Vector3(width / doors - 0.012, height - 0.1, 0.02),
			Color(0.62, 0.66, 0.68) if is_mirror else color * 1.06, Look.PAINT if is_mirror else Look.WOOD,
			0.95 if is_mirror else 0.45, 0
		)
		canvas.box(
			at, Vector3(x + (width / doors * 0.5 - 0.05) * (1.0 if door % 2 == 0 else -1.0), 1.05, DEPTH * 0.5 + 0.035),
			Vector3(0.014, 0.3, 0.02), _CHROME, Look.METAL, 0.7, 0
		)
	canvas.obstruct(at, Vector3(0.0, height * 0.5, 0.0), Vector3(width, height, DEPTH + 0.04))


## Küchenzeile mit Spüle, Kochfeld, Backofen und Hängeschränken; Tiefe 0,65 m.
static func kitchen_line(canvas: InteriorCanvas, at: Transform3D, width: float, front: Color) -> void:
	const DEPTH: float = 0.62
	var top: Color = [Color(0.22, 0.22, 0.23), Color(0.6, 0.46, 0.3), Color(0.72, 0.71, 0.69)][canvas.random.randi() % 3]
	canvas.box(at, Vector3(0.0, 0.05, -0.03), Vector3(width, 0.1, DEPTH - 0.06), _DARK)
	canvas.box(at, Vector3(0.0, 0.48, 0.0), Vector3(width, 0.78, DEPTH - 0.04), front * 0.9, Look.PAINT, 0.5, 0)
	canvas.box(at, Vector3(0.0, 0.89, 0.01), Vector3(width, 0.04, DEPTH), top, Look.PAINT, 0.7, 0)
	canvas.box(
		at, Vector3(0.0, 1.18, -DEPTH * 0.5 + 0.01), Vector3(width, 0.56, 0.02), top.lerp(_WHITE, 0.5), Look.TILES, 0.7, 0
	)
	var units: int = maxi(3, roundi(width / 0.6))
	var each: float = width / units
	for unit: int in units:
		var x: float = (unit - (units - 1) * 0.5) * each
		var is_oven: bool = unit == 1
		canvas.box(
			at, Vector3(x, 0.49, DEPTH * 0.5 - 0.005), Vector3(each - 0.012, 0.74, 0.02), _DARK if is_oven else front,
			Look.SCREEN if is_oven else Look.PAINT, 0.8 if is_oven else 0.55, 0
		)
		canvas.box(at, Vector3(x, 0.8, DEPTH * 0.5 + 0.02), Vector3(each * 0.55, 0.014, 0.02), _CHROME, Look.METAL, 0.7, 0)
		if is_oven:
			canvas.box(at, Vector3(x, 0.914, 0.0), Vector3(0.56, 0.008, 0.48), _DARK, Look.PAINT, 0.95, 0)
			canvas.box(at, Vector3(x, 1.62, -0.08), Vector3(0.58, 0.1, 0.44), _CHROME, Look.METAL, 0.7, 0)
			canvas.box(at, Vector3(x, 1.95, -0.18), Vector3(0.24, 0.6, 0.24), _CHROME, Look.METAL, 0.7, 0)
			continue
		canvas.box(at, Vector3(x, 1.82, -0.13), Vector3(each - 0.012, 0.72, 0.34), front, Look.PAINT, 0.55, 0)
		if unit == units - 2:
			canvas.box(at, Vector3(x, 0.913, 0.02), Vector3(0.5, 0.01, 0.4), _CHROME, Look.METAL, 0.8, 0)
			canvas.tube(at, Vector3(x, 0.9, -0.2), Vector3(x, 1.2, -0.2), 0.014, _CHROME)
			canvas.tube(at, Vector3(x, 1.2, -0.2), Vector3(x, 1.17, 0.0), 0.012, _CHROME)
	canvas.obstruct(at, Vector3(0.0, 1.1, 0.0), Vector3(width, 2.2, DEPTH))


## Freistehende Kochinsel, 0,95 m tief, mit zwei Hockern davor.
static func kitchen_island(canvas: InteriorCanvas, at: Transform3D, width: float, front: Color) -> void:
	canvas.box(at, Vector3(0.0, 0.45, 0.0), Vector3(width, 0.86, 0.85), front, Look.PAINT, 0.55)
	canvas.box(at, Vector3(0.0, 0.9, 0.0), Vector3(width + 0.06, 0.05, 0.95), Color(0.2, 0.2, 0.21), Look.PAINT, 0.8, 0)
	canvas.box(at, Vector3(-width * 0.2, 0.928, -0.1), Vector3(0.7, 0.006, 0.45), _DARK, Look.PAINT, 0.95, 0)
	for x: float in [-0.35, 0.35] as Array[float]:
		Seating.stool(canvas, at.translated_local(Vector3(x, 0.0, 0.72)), 0.64, canvas.pick(Assortment.fabric()))
	Shelving.fill(canvas, at, Vector3(width * 0.12, 0.93, -0.1), width * 0.3, 0.3, 0.4, Assortment.Topic.HONEY)
	canvas.obstruct(at, Vector3(0.0, 0.5, 0.0), Vector3(width + 0.06, 1.0, 0.95))


## Wohnzimmer: Sofa, Teppich, Tisch und Leuchte; belegt 2,8 × 2,9 m.
static func living_set(canvas: InteriorCanvas, at: Transform3D) -> void:
	var color: Color = canvas.pick(Assortment.fabric())
	var rug: Color = canvas.pick(Assortment.fabric()).lerp(_WHITE, 0.4)
	canvas.box(at, Vector3(0.0, 0.008, 0.3), Vector3(2.4, 0.016, 2.0), rug, Look.CARPET, 0.0)
	Seating.sofa(canvas, at.translated_local(Vector3(0.0, 0.0, -0.95)), 2.2, color)
	Seating.table(canvas, at.translated_local(Vector3(0.0, 0.0, 0.35)), Vector3(1.0, 0.42, 0.55), any_wood(canvas))
	floor_lamp(canvas, at.translated_local(Vector3(1.28, 0.0, -1.1)))


static func floor_lamp(canvas: InteriorCanvas, at: Transform3D) -> void:
	canvas.turned(at, Vector3.ZERO, [Vector2(0.0, 0.03), Vector2(0.15, 0.02), Vector2(0.15, 0.0)], _DARK, Look.METAL, 0.5)
	canvas.tube(at, Vector3.ZERO, Vector3(0.0, 1.45, 0.0), 0.012, _DARK)
	canvas.turned(
		at, Vector3(0.0, 1.4, 0.0), [Vector2(0.12, 0.28), Vector2(0.19, 0.0)], Color(1.0, 0.86, 0.62), Look.GLOW, 0.0
	)


## Kaminofen mit Feuer und Rohr bis unter die Decke.
static func stove(canvas: InteriorCanvas, at: Transform3D, ceiling: float) -> void:
	var body: Color = [_DARK, Color(0.3, 0.3, 0.31), Color(0.6, 0.57, 0.52)][canvas.random.randi() % 3]
	canvas.box(at, Vector3(0.0, 0.03, 0.05), Vector3(0.9, 0.06, 0.9), Color(0.35, 0.36, 0.37), Look.CONCRETE, 0.5)
	canvas.box(at, Vector3(0.0, 0.62, 0.0), Vector3(0.55, 1.12, 0.45), body, Look.METAL, 0.35, 0)
	canvas.box(at, Vector3(0.0, 0.74, 0.228), Vector3(0.42, 0.5, 0.01), Color(0.05, 0.03, 0.02), Look.PAINT, 0.9, 0)
	for billet: int in 2:
		canvas.box(
			at, Vector3(0.0, 0.53 + billet * 0.05, 0.236), Vector3(0.3 - billet * 0.06, 0.04, 0.006), Color(0.16, 0.08, 0.04)
		)
	for flame: int in 7:
		var height: float = canvas.random.randf_range(0.14, 0.24) * (1.0 - absf(flame - 3) * 0.16)
		var foot: Vector3 = Vector3((flame - 3) * 0.04, 0.55, 0.234)
		var lean: float = canvas.random.randf_range(-0.03, 0.03)
		var heat: Color = Color(1.0, canvas.random.randf_range(0.3, 0.62), 0.1)
		canvas.solid.add_polygon([
			Vector2(-0.012, 0.0), Vector2(0.012, 0.0), Vector2(0.03, height * 0.32), Vector2(0.018 + lean * 0.5, height * 0.66),
			Vector2(lean, height), Vector2(-0.02 + lean * 0.3, height * 0.6), Vector2(-0.03, height * 0.28),
		], at * Transform3D(Basis.IDENTITY, foot + Vector3(0.0, 0.0, 0.002 + flame * 0.001)), heat)
	canvas.finish(Look.GLOW, 0.0)
	canvas.tube(at, Vector3(0.0, 1.18, -0.05), Vector3(0.0, ceiling, -0.05), 0.075, _DARK)
	canvas.obstruct(at, Vector3(0.0, 0.7, 0.0), Vector3(0.9, 1.4, 0.9))


## Badausstellung: Waschtisch mit Spiegel oder Wanne; belegt 1,9 × 1,0 m.
static func bathroom(canvas: InteriorCanvas, at: Transform3D, has_tub: bool) -> void:
	canvas.box(at, Vector3(0.0, 1.0, -0.47), Vector3(1.9, 2.0, 0.05), Color(0.55, 0.62, 0.64), Look.TILES, 0.8, 0)
	if has_tub:
		ShapeKit.rounded_box(
			canvas.solid, at.translated_local(Vector3(0.0, 0.29, 0.0)), Vector3(1.75, 0.58, 0.78), 0.14, _WHITE, 3
		)
		canvas.finish(Look.PAINT, 0.9)
		canvas.box(at, Vector3(0.0, 0.584, 0.0), Vector3(1.46, 0.006, 0.52), Color(0.62, 0.74, 0.78), Look.PAINT, 0.95, 0)
		canvas.tube(at, Vector3(0.7, 0.55, -0.42), Vector3(0.7, 0.9, -0.42), 0.016, _CHROME)
	else:
		canvas.box(at, Vector3(0.0, 0.58, -0.15), Vector3(1.2, 0.46, 0.48), any_wood(canvas), Look.WOOD, 0.4, 0)
		canvas.box(at, Vector3(0.0, 0.84, -0.14), Vector3(1.26, 0.08, 0.52), _WHITE, Look.PAINT, 0.9, 0)
		canvas.box(at, Vector3(0.0, 0.883, -0.1), Vector3(0.52, 0.006, 0.32), Color(0.6, 0.62, 0.63), Look.PAINT, 0.9, 0)
		canvas.box(at, Vector3(0.0, 1.5, -0.43), Vector3(1.1, 0.75, 0.02), Color(0.62, 0.67, 0.7), Look.PAINT, 0.98, 0)
		canvas.box(at, Vector3(0.0, 1.92, -0.41), Vector3(0.9, 0.04, 0.05), Color(1.0, 0.96, 0.88), Look.GLOW, 0.0, 0)
	canvas.obstruct(at, Vector3(0.0, 1.0, -0.1), Vector3(1.9, 2.0, 0.85))


## Musterwand für Fliesen, Böden, Farben oder Stoffe; 1,5 m breit.
static func sample_wall(canvas: InteriorCanvas, at: Transform3D, height: float, look: InteriorCanvas.Look) -> void:
	canvas.box(at, Vector3(0.0, height * 0.5, -0.12), Vector3(1.5, height, 0.06), Color(0.8, 0.8, 0.78))
	var rows: int = maxi(2, floori((height - 0.3) / 0.52))
	for row: int in rows:
		for column: int in 3:
			var tone: float = canvas.random.randf_range(0.45, 1.15)
			var color: Color = canvas.pick(Assortment.fabric())
			if look != Look.CLOTH:
				color = any_wood(canvas) if look == Look.PLANKS else canvas.pick(_STONES)
			var tilted: Transform3D = at * Transform3D(
				Basis(Vector3.RIGHT, -0.12), Vector3((column - 1) * 0.48, 0.45 + row * 0.52, -0.02)
			)
			canvas.box(tilted, Vector3.ZERO, Vector3(0.43, 0.46, 0.02), (color * tone).clamp(), look, 0.5, 0)
		canvas.box(at, Vector3(0.0, 0.2 + row * 0.52, 0.0), Vector3(1.48, 0.02, 0.12), _CHROME, Look.METAL, 0.5, 0)
	canvas.obstruct(at, Vector3(0.0, height * 0.5, -0.05), Vector3(1.5, height, 0.25))
