class_name FacadeParts
extends RefCounted
## Formen von Läden, Blumenkästen, Geländern und allem anderen, was [BuildingKit] an Wände hängt.

const _LEAVES: Array[Color] = [
	Color(0.2, 0.33, 0.13), Color(0.27, 0.4, 0.16), Color(0.33, 0.45, 0.2)
]

var _canvas: PartCanvas
## Teile, die es nur im Sommer gibt.
var _summer: SurfaceBuilder
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(canvas: PartCanvas, summer: SurfaceBuilder, seed_value: int) -> void:
	_canvas = canvas
	_summer = summer
	_random.seed = seed_value


func add_louvred_shutter() -> void:
	const SLATS: int = 17
	if _canvas.is_coarse:
		_add_plain_shutter()
		return
	_add_shutter_frame(0.055)
	for slat: int in SLATS:
		var low: float = 0.05 + 0.9 * slat / SLATS
		var high: float = low + 0.9 / SLATS
		# Schräg stehende Leiste: oben an der Wand, unten vorn.
		_canvas.paint.add_quad(
			Vector3(0.1, high, 0.012), Vector3(0.9, high, 0.012), Vector3(0.9, low, 0.036),
			Vector3(0.1, low, 0.036), Rect2(0.0, 0.0, 1.0, 1.0), Color(0.86, 0.86, 0.86)
		)


## Rahmen des Ladens, 1 m breit und 1 m hoch.
func _add_shutter_frame(stile: float) -> void:
	for x: float in [stile, 1.0 - stile] as Array[float]:
		_canvas.box(Vector3(x, 0.5, 0.03), Vector3(stile, 0.5, 0.017), Color.WHITE)
	for y: float in [0.025, 0.5, 0.975] as Array[float]:
		_canvas.box(Vector3(0.5, y, 0.028), Vector3(0.5 - stile, 0.025, 0.015), Color.WHITE)


## Laden aus der Ferne: die Lamellen verschmelzen, ihre Neigung bestimmt weiter das Licht.
func _add_plain_shutter() -> void:
	const TILT: Vector3 = Vector3(0.0, 0.41, 0.91)
	const FACE: Rect2 = Rect2(0.0, 0.0, 1.0, 1.0)
	var paint: SurfaceBuilder = _canvas.paint
	paint.add_quad(
		Vector3(0, 1, 0.047), Vector3(1, 1, 0.047), Vector3(1, 0, 0.047), Vector3(0, 0, 0.047), FACE
	)
	for low: float in [0.05, 0.525] as Array[float]:
		var first: int = paint.vertices.size()
		paint.add_quad(
			Vector3(0.11, low + 0.425, 0.05), Vector3(0.89, low + 0.425, 0.05), Vector3(0.89, low, 0.05),
			Vector3(0.11, low, 0.05), FACE, Color(0.86, 0.86, 0.86)
		)
		for corner: int in range(first, first + 4):
			paint.normals[corner] = TILT


func add_board_shutter() -> void:
	const BOARDS: int = 4
	var gap: float = 0.0 if _canvas.is_coarse else 0.006
	for board: int in BOARDS:
		var x: float = (board + 0.5) / BOARDS
		var tone: float = 0.9 + 0.1 * ((board * 7) % 4) / 3.0
		_canvas.box(Vector3(x, 0.5, 0.022), Vector3(0.5 / BOARDS - gap, 0.5, 0.012), Color(tone, tone, tone))
	for y: float in [0.16, 0.84] as Array[float]:
		_canvas.box(Vector3(0.5, y, 0.042), Vector3(0.46, 0.035, 0.01), Color(0.88, 0.88, 0.88))


## Kasten mit dichtem Laub und Blüten; 1 m breit.
func add_flower_box(blossoms: Array[Color]) -> void:
	_canvas.box(Vector3(0.5, 0.07, 0.13), Vector3(0.47, 0.08, 0.085), Color(0.4, 0.27, 0.19))
	if _canvas.is_coarse:
		for number: int in 12:
			var is_blossom: bool = number % 2 == 1
			_add_petal(
				Vector3((number + 0.5) / 12.0, 0.2 + 0.05 * (number * 5 % 3), 0.17 if is_blossom else 0.13),
				0.062 if is_blossom else 0.085,
				blossoms[number % 4 % blossoms.size()] if is_blossom else _LEAVES[number % _LEAVES.size()]
			)
		return
	for number: int in 190:
		var is_blossom: bool = number >= 100
		var spread: float = _random.randfn(0.0, 0.055)
		var place: Vector3 = Vector3(
			_random.randf_range(0.05, 0.95),
			0.2 + _random.randf_range(-0.06, 0.13) - (0.1 if spread > 0.05 else 0.0),
			0.14 + clampf(spread, -0.08, 0.13)
		)
		var size: float = _random.randf_range(0.022, 0.034)
		var color: Color = _LEAVES[number % _LEAVES.size()]
		if is_blossom:
			place += Vector3(0.0, 0.04, 0.03)
			size = _random.randf_range(0.015, 0.024)
			color = blossoms[number % blossoms.size()] * _random.randf_range(0.85, 1.05)
		_add_petal(place, size, color)


func _add_petal(place: Vector3, size: float, color: Color) -> void:
	var out: Vector3 = Vector3(
		_random.randf_range(-0.8, 0.8), _random.randf_range(-0.1, 1.0), _random.randf_range(0.2, 1.0)
	).normalized()
	var right: Vector3 = out.cross(Vector3.UP).normalized() * size
	var up: Vector3 = right.cross(out).normalized() * size
	_summer.add_quad(
		place - right + up, place + right + up, place + right - up, place - right - up,
		Rect2(0.0, 0.0, 1.0, 1.0), color
	)


func add_bar_railing() -> void:
	const BARS: int = 9
	_canvas.box(Vector3(0.5, 0.985, 0.0), Vector3(0.5, 0.015, 0.022), Color.WHITE)
	_canvas.box(Vector3(0.5, 0.09, 0.0), Vector3(0.5, 0.012, 0.012), Color.WHITE)
	for bar: int in BARS:
		var x: float = (bar + 0.5) / BARS
		_canvas.tube(Vector3(x, 0.09, 0.0), Vector3(x, 0.98, 0.0), 0.007, 4, Color.WHITE)
	_canvas.box(Vector3(0.0, 0.49, 0.0), Vector3(0.018, 0.5, 0.018), Color.WHITE)


func add_board_railing() -> void:
	const BOARDS: int = 7
	var gap: float = 0.0 if _canvas.is_coarse else 0.008
	_canvas.box(Vector3(0.5, 0.98, 0.0), Vector3(0.5, 0.022, 0.05), Color(0.92, 0.92, 0.92))
	for y: float in [0.2, 0.78] as Array[float]:
		_canvas.box(Vector3(0.5, y, -0.03), Vector3(0.5, 0.035, 0.018), Color(0.85, 0.85, 0.85))
	for board: int in BOARDS:
		var x: float = (board + 0.5) / BOARDS
		var tone: float = 0.9 + 0.1 * ((board * 5) % 3) / 2.0
		_canvas.box(Vector3(x, 0.5, 0.0), Vector3(0.5 / BOARDS - gap, 0.42, 0.012), Color(tone, tone, tone))


func add_glass_railing() -> void:
	_canvas.tube(Vector3(0.0, 0.99, 0.0), Vector3(1.0, 0.99, 0.0), 0.021, 8, Color.WHITE)
	_canvas.box(Vector3(0.0, 0.49, 0.0), Vector3(0.018, 0.5, 0.018), Color.WHITE)
	for face: float in [1.0, -1.0] as Array[float]:
		var from: float = 0.04 if face > 0.0 else 0.96
		var to: float = 1.0 - from
		_canvas.glass.add_quad(
			Vector3(from, 0.93, 0.006 * face), Vector3(to, 0.93, 0.006 * face),
			Vector3(to, 0.08, 0.006 * face), Vector3(from, 0.08, 0.006 * face), Rect2(0, 0, 1, 1)
		)


func add_wall_lamp() -> void:
	const METAL: Color = Color(0.2, 0.2, 0.21)
	_canvas.box(Vector3(0.0, 0.0, 0.015), Vector3(0.045, 0.06, 0.015), METAL)
	_canvas.box(Vector3(0.0, 0.03, 0.07), Vector3(0.012, 0.012, 0.05), METAL)
	_canvas.box(Vector3(0.0, 0.11, 0.12), Vector3(0.065, 0.012, 0.065), METAL)
	_canvas.lens.add_box(Vector3(0.0, 0.02, 0.12), Basis.from_scale(Vector3(0.045, 0.078, 0.045)))
	_canvas.box(Vector3(0.0, -0.065, 0.12), Vector3(0.05, 0.008, 0.05), METAL)


func add_mailbox() -> void:
	_canvas.box(Vector3(0.0, 0.0, 0.055), Vector3(0.18, 0.16, 0.055), Color.WHITE)
	_canvas.box(Vector3(0.0, 0.125, 0.065), Vector3(0.188, 0.045, 0.062), Color(0.88, 0.88, 0.88))
	_canvas.box(Vector3(0.0, -0.21, 0.05), Vector3(0.17, 0.045, 0.045), Color(0.8, 0.8, 0.8))


## Kübel mit gestutztem Buchs.
func add_planter() -> void:
	var rings: int = 3 if _canvas.is_coarse else 7
	var sides: int = 5 if _canvas.is_coarse else 12
	_canvas.paint.add_tube(Vector3.ZERO, Vector3.UP * 0.34, 0.13, 0.18, sides, Color(0.5, 0.31, 0.23))
	_canvas.box(Vector3(0.0, 0.32, 0.0), Vector3(0.12, 0.004, 0.12), Color(0.18, 0.13, 0.1))
	var first: int = _canvas.paint.vertices.size()
	for ring: int in rings + 1:
		for side: int in sides + 1:
			var polar: float = PI * ring / rings
			var angle: float = TAU * (side % sides) / sides
			var normal: Vector3 = Vector3(sin(polar) * cos(angle), cos(polar), sin(polar) * sin(angle))
			var tone: float = 0.75 + 0.35 * fposmod((ring * 7 + (side % sides) * 5) * 0.37, 1.0)
			var bump: float = 0.215 + 0.02 * fposmod((ring * 3 + (side % sides) * 11) * 0.61, 1.0)
			_canvas.paint.add_vertex(
				Vector3.UP * 0.55 + normal * bump, normal, Vector2.ZERO,
				Color(0.17 * tone, 0.27 * tone, 0.1 * tone)
			)
	for ring: int in rings:
		for side: int in sides:
			var a: int = first + ring * (sides + 1) + side
			if ring > 0:
				_canvas.paint.add_triangle(a, a + sides + 2, a + 1)
			if ring < rings - 1:
				_canvas.paint.add_triangle(a, a + sides + 1, a + sides + 2)


## Ausgefahrene Markise, 1 m breit.
func add_awning() -> void:
	const STRIPES: int = 6
	const DROP: float = 0.55
	const DEPTH: float = BuildingKit.AWNING_DEPTH
	_canvas.box(Vector3(0.5, 0.03, 0.07), Vector3(0.5, 0.06, 0.07), Color(0.85, 0.85, 0.84))
	for stripe: int in STRIPES:
		var from: float = stripe / float(STRIPES)
		var to: float = (stripe + 1) / float(STRIPES)
		var color: Color = Color(0.9, 0.88, 0.82) if stripe % 2 == 0 else Color(0.62, 0.5, 0.3)
		_summer.add_quad(
			Vector3(from, 0.0, 0.1), Vector3(to, 0.0, 0.1), Vector3(to, -DROP, DEPTH),
			Vector3(from, -DROP, DEPTH), Rect2(0, 0, 1, 1), color
		)
		_summer.add_quad(
			Vector3(from, -DROP, DEPTH), Vector3(to, -DROP, DEPTH), Vector3(to, -DROP - 0.18, DEPTH + 0.01),
			Vector3(from, -DROP - 0.18, DEPTH + 0.01), Rect2(0, 0, 1, 1), color
		)


func add_bench() -> void:
	const WOOD: Color = Color(0.5, 0.34, 0.2)
	for z: float in [0.16, 0.27, 0.38] as Array[float]:
		_canvas.box(Vector3(0.0, 0.44, z), Vector3(0.75, 0.018, 0.048), WOOD)
	for y: float in [0.62, 0.76] as Array[float]:
		_canvas.box(Vector3(0.0, y, 0.07), Vector3(0.75, 0.048, 0.015), WOOD)
	for x: float in [-0.6, 0.6] as Array[float]:
		_canvas.box(Vector3(x, 0.21, 0.36), Vector3(0.03, 0.21, 0.03), WOOD * 0.8)
		_canvas.box(Vector3(x, 0.41, 0.1), Vector3(0.03, 0.41, 0.03), WOOD * 0.8)
