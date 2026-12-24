class_name BuildingKit
extends RefCounted
## Vorgefertigte Bauteile an Fassaden und auf Dächern. Jedes gibt es einmal; Kacheln speichern
## nur Lage und Farbe.
##
## Wandteile stehen im Ursprung an der Wand: x läuft an der Wand entlang, y nach oben, z nach
## außen. Läden, Blumenkästen und Geländer sind 1 m breit und werden gestreckt.

enum Part {
	SHUTTER_LOUVRE, SHUTTER_BOARD, FLOWERS_RED, FLOWERS_MIXED, FLOWERS_WHITE, RAIL_BARS,
	RAIL_BOARDS, RAIL_GLASS, WALL_LAMP, MAILBOX, PLANTER, DISH, ANTENNA, RIDGE_CAP, CHIMNEY_POT,
	CHIMNEY_HOOD, FLUE, VENT_PIPE, SNOW_GUARD, AWNING, BENCH
}

const RAIL_HEIGHT: float = 1.0
const _FLAT: Array[Part] = [Part.SHUTTER_LOUVRE, Part.SHUTTER_BOARD]
const _FINE: Array[Part] = [
	Part.WALL_LAMP, Part.MAILBOX, Part.RIDGE_CAP, Part.CHIMNEY_POT, Part.VENT_PIPE, Part.SNOW_GUARD
]
const RIDGE_CAP_LENGTH: float = 0.36
const FLUE_HEIGHT: float = 1.4

const _SUMMER_SHADER: Shader = preload("res://src/world/buildings/summer_decor.gdshader")
const _LEAVES: Array[Color] = [
	Color(0.2, 0.33, 0.13), Color(0.27, 0.4, 0.16), Color(0.33, 0.45, 0.2)
]

## Nummern wie [enum Part].
var atlas: PartAtlas = PartAtlas.new()

var _canvas: PartCanvas
var _summer: SurfaceBuilder
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(materials: WorldMaterials) -> void:
	var summer: ShaderMaterial = ShaderMaterial.new()
	summer.shader = _SUMMER_SHADER
	for part: int in Part.size():
		_canvas = PartCanvas.new(Vector3.ZERO)
		_summer = SurfaceBuilder.new()
		_random.seed = part + 11
		_shape(part as Part)
		var surfaces: Dictionary[ShaderMaterial, SurfaceBuilder] = _canvas.surfaces(materials)
		surfaces[summer] = _summer
		var role: PartAtlas.Role = PartAtlas.Role.FINE if part in _FINE else PartAtlas.Role.SOLID
		atlas.add(surfaces, PartAtlas.Role.FLAT if part in _FLAT else role)
	atlas.finish()


func _shape(part: Part) -> void:
	match part:
		Part.SHUTTER_LOUVRE:
			_add_louvred_shutter()
		Part.SHUTTER_BOARD:
			_add_board_shutter()
		Part.FLOWERS_RED:
			_add_flower_box([Color(0.78, 0.07, 0.08), Color(0.7, 0.05, 0.1)])
		Part.FLOWERS_MIXED:
			_add_flower_box([Color(0.86, 0.36, 0.52), Color(0.45, 0.14, 0.55), Color(0.92, 0.9, 0.88)])
		Part.FLOWERS_WHITE:
			_add_flower_box([Color(0.92, 0.91, 0.88), Color(0.88, 0.7, 0.2)])
		Part.RAIL_BARS:
			_add_bar_railing()
		Part.RAIL_BOARDS:
			_add_board_railing()
		Part.RAIL_GLASS:
			_add_glass_railing()
		Part.WALL_LAMP:
			_add_wall_lamp()
		Part.MAILBOX:
			_add_mailbox()
		Part.PLANTER:
			_add_planter()
		Part.DISH:
			_add_dish()
		Part.ANTENNA:
			_add_antenna()
		Part.RIDGE_CAP:
			_add_ridge_cap()
		Part.CHIMNEY_POT:
			_tube(Vector3(0, -0.05, 0), Vector3(0, 0.26, 0), 0.11, 10, Color(0.55, 0.33, 0.25))
			_tube(Vector3(0, 0.22, 0), Vector3(0, 0.29, 0), 0.13, 10, Color(0.5, 0.3, 0.23))
		Part.CHIMNEY_HOOD:
			_add_chimney_hood()
		Part.FLUE:
			_add_flue()
		Part.VENT_PIPE:
			_tube(Vector3(0, -0.2, 0), Vector3(0, 0.36, 0), 0.055, 8, Color.WHITE)
			_tube(Vector3(0, 0.3, 0), Vector3(0, 0.42, 0), 0.08, 8, Color.WHITE)
			_box(Vector3(0, 0.42, 0), Vector3(0.075, 0.006, 0.075), Color.WHITE)
		Part.SNOW_GUARD:
			_add_snow_guard()
		Part.AWNING:
			_add_awning()
		Part.BENCH:
			_add_bench()


func _box(center: Vector3, half: Vector3, color: Color) -> void:
	_canvas.painted_box(center, Basis.from_scale(half), color)


func _tube(from: Vector3, to: Vector3, radius: float, sides: int, color: Color) -> void:
	_canvas.tube(from, to, radius, sides, color)


## Rahmen des Ladens, 1 m breit und 1 m hoch.
func _add_shutter_frame(stile: float) -> void:
	for x: float in [stile, 1.0 - stile] as Array[float]:
		_box(Vector3(x, 0.5, 0.03), Vector3(stile, 0.5, 0.017), Color.WHITE)
	for y: float in [0.025, 0.5, 0.975] as Array[float]:
		_box(Vector3(0.5, y, 0.028), Vector3(0.5 - stile, 0.025, 0.015), Color.WHITE)


func _add_louvred_shutter() -> void:
	const SLATS: int = 17
	_add_shutter_frame(0.055)
	for slat: int in SLATS:
		var low: float = 0.05 + 0.9 * slat / SLATS
		var high: float = low + 0.9 / SLATS
		# Schräg stehende Leiste: oben an der Wand, unten vorn.
		_canvas.paint.add_quad(
			Vector3(0.1, high, 0.012), Vector3(0.9, high, 0.012), Vector3(0.9, low, 0.036),
			Vector3(0.1, low, 0.036), Rect2(0.0, 0.0, 1.0, 1.0), Color(0.86, 0.86, 0.86)
		)


func _add_board_shutter() -> void:
	const BOARDS: int = 4
	for board: int in BOARDS:
		var x: float = (board + 0.5) / BOARDS
		var tone: float = 0.9 + 0.1 * ((board * 7) % 4) / 3.0
		_box(Vector3(x, 0.5, 0.022), Vector3(0.5 / BOARDS - 0.006, 0.5, 0.012), Color(tone, tone, tone))
	for y: float in [0.16, 0.84] as Array[float]:
		_box(Vector3(0.5, y, 0.042), Vector3(0.46, 0.035, 0.01), Color(0.88, 0.88, 0.88))


## Kasten mit dichtem Laub und Blüten; 1 m breit.
func _add_flower_box(blossoms: Array[Color]) -> void:
	_box(Vector3(0.5, 0.07, 0.13), Vector3(0.47, 0.08, 0.085), Color(0.4, 0.27, 0.19))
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


func _add_bar_railing() -> void:
	const BARS: int = 9
	_box(Vector3(0.5, 0.985, 0.0), Vector3(0.5, 0.015, 0.022), Color.WHITE)
	_box(Vector3(0.5, 0.09, 0.0), Vector3(0.5, 0.012, 0.012), Color.WHITE)
	for bar: int in BARS:
		var x: float = (bar + 0.5) / BARS
		_tube(Vector3(x, 0.09, 0.0), Vector3(x, 0.98, 0.0), 0.007, 4, Color.WHITE)
	_box(Vector3(0.0, 0.49, 0.0), Vector3(0.018, 0.5, 0.018), Color.WHITE)


func _add_board_railing() -> void:
	const BOARDS: int = 7
	_box(Vector3(0.5, 0.98, 0.0), Vector3(0.5, 0.022, 0.05), Color(0.92, 0.92, 0.92))
	for y: float in [0.2, 0.78] as Array[float]:
		_box(Vector3(0.5, y, -0.03), Vector3(0.5, 0.035, 0.018), Color(0.85, 0.85, 0.85))
	for board: int in BOARDS:
		var x: float = (board + 0.5) / BOARDS
		var tone: float = 0.9 + 0.1 * ((board * 5) % 3) / 2.0
		_box(Vector3(x, 0.5, 0.0), Vector3(0.5 / BOARDS - 0.008, 0.42, 0.012), Color(tone, tone, tone))


func _add_glass_railing() -> void:
	_tube(Vector3(0.0, 0.99, 0.0), Vector3(1.0, 0.99, 0.0), 0.021, 8, Color.WHITE)
	_box(Vector3(0.0, 0.49, 0.0), Vector3(0.018, 0.5, 0.018), Color.WHITE)
	for face: float in [1.0, -1.0] as Array[float]:
		var from: float = 0.04 if face > 0.0 else 0.96
		var to: float = 1.0 - from
		_canvas.glass.add_quad(
			Vector3(from, 0.93, 0.006 * face), Vector3(to, 0.93, 0.006 * face),
			Vector3(to, 0.08, 0.006 * face), Vector3(from, 0.08, 0.006 * face), Rect2(0, 0, 1, 1)
		)


func _add_wall_lamp() -> void:
	const METAL: Color = Color(0.2, 0.2, 0.21)
	_box(Vector3(0.0, 0.0, 0.015), Vector3(0.045, 0.06, 0.015), METAL)
	_box(Vector3(0.0, 0.03, 0.07), Vector3(0.012, 0.012, 0.05), METAL)
	_box(Vector3(0.0, 0.11, 0.12), Vector3(0.065, 0.012, 0.065), METAL)
	_canvas.lens.add_box(Vector3(0.0, 0.02, 0.12), Basis.from_scale(Vector3(0.045, 0.078, 0.045)))
	_box(Vector3(0.0, -0.065, 0.12), Vector3(0.05, 0.008, 0.05), METAL)


func _add_mailbox() -> void:
	_box(Vector3(0.0, 0.0, 0.055), Vector3(0.18, 0.16, 0.055), Color.WHITE)
	_box(Vector3(0.0, 0.125, 0.065), Vector3(0.188, 0.045, 0.062), Color(0.88, 0.88, 0.88))
	_box(Vector3(0.0, -0.21, 0.05), Vector3(0.17, 0.045, 0.045), Color(0.8, 0.8, 0.8))


## Kübel mit gestutztem Buchs.
func _add_planter() -> void:
	const RINGS: int = 7
	const SIDES: int = 12
	_canvas.paint.add_tube(Vector3.ZERO, Vector3.UP * 0.34, 0.13, 0.18, 12, Color(0.5, 0.31, 0.23))
	_box(Vector3(0.0, 0.32, 0.0), Vector3(0.12, 0.004, 0.12), Color(0.18, 0.13, 0.1))
	var first: int = _canvas.paint.vertices.size()
	for ring: int in RINGS + 1:
		for side: int in SIDES + 1:
			var polar: float = PI * ring / RINGS
			var angle: float = TAU * (side % SIDES) / SIDES
			var normal: Vector3 = Vector3(sin(polar) * cos(angle), cos(polar), sin(polar) * sin(angle))
			var tone: float = 0.75 + 0.35 * fposmod((ring * 7 + (side % SIDES) * 5) * 0.37, 1.0)
			var bump: float = 0.215 + 0.02 * fposmod((ring * 3 + (side % SIDES) * 11) * 0.61, 1.0)
			_canvas.paint.add_vertex(
				Vector3.UP * 0.55 + normal * bump, normal, Vector2.ZERO,
				Color(0.17 * tone, 0.27 * tone, 0.1 * tone)
			)
	for ring: int in RINGS:
		for side: int in SIDES:
			var a: int = first + ring * (SIDES + 1) + side
			_canvas.paint.add_triangle(a, a + 1, a + SIDES + 2)
			_canvas.paint.add_triangle(a, a + SIDES + 2, a + SIDES + 1)


## Satellitenschüssel; blickt nach +z und um 32° nach oben. Der Mast steht im Ursprung.
func _add_dish() -> void:
	const RINGS: int = 3
	const SIDES: int = 14
	const RADIUS: float = 0.4
	_tube(Vector3(0, -0.9, 0), Vector3(0, 0.12, 0), 0.022, 6, Color(0.6, 0.61, 0.62))
	var frame: Transform3D = Transform3D(
		Basis(Vector3.RIGHT, deg_to_rad(-32.0)), Vector3(0.0, 0.05, 0.09)
	)
	for face: float in [1.0, -1.0] as Array[float]:
		var first: int = _canvas.paint.vertices.size()
		for ring: int in RINGS + 1:
			for side: int in SIDES + 1:
				var radius: float = RADIUS * ring / RINGS
				var angle: float = TAU * side / SIDES
				var place: Vector3 = Vector3(cos(angle) * radius, sin(angle) * radius, radius * radius * 0.55)
				var normal: Vector3 = Vector3(-place.x * 1.1, -place.y * 1.1, 1.0).normalized() * face
				_canvas.paint.add_vertex(
					frame * (place + Vector3(0.0, 0.0, 0.004 * face)), frame.basis * normal, Vector2.ZERO,
					Color.WHITE
				)
		for ring: int in RINGS:
			for side: int in SIDES:
				var a: int = first + ring * (SIDES + 1) + side
				var b: int = a + SIDES + 1
				if face > 0.0:
					_canvas.paint.add_triangle(a, b + 1, b)
					_canvas.paint.add_triangle(a, a + 1, b + 1)
				else:
					_canvas.paint.add_triangle(a, b, b + 1)
					_canvas.paint.add_triangle(a, b + 1, a + 1)
	var focus: Vector3 = frame * Vector3(0.0, -0.12, 0.42)
	_tube(frame * Vector3(0.0, -RADIUS, 0.09), focus, 0.011, 5, Color(0.55, 0.55, 0.56))
	_tube(focus + frame.basis.z * 0.05, focus - frame.basis.z * 0.05, 0.03, 8, Color(0.75, 0.75, 0.74))


func _add_antenna() -> void:
	const METAL: Color = Color(0.55, 0.56, 0.57)
	_tube(Vector3(0, -0.3, 0), Vector3(0, 2.3, 0), 0.021, 6, METAL)
	for level: float in [1.55, 2.2] as Array[float]:
		_tube(Vector3(-0.15, level, 0), Vector3(1.05, level, 0), 0.01, 4, METAL)
		for rod: int in 8:
			var x: float = -0.12 + rod * 0.16
			var half: float = 0.2 - rod * 0.01
			_tube(Vector3(x, level, -half), Vector3(x, level, half), 0.005, 3, METAL)


## Halbrunder Firstziegel entlang x, vorn mit Wulst über dem Nachbarn.
func _add_ridge_cap() -> void:
	const SIDES: int = 5
	for part: int in 2:
		var radius: float = 0.135 if part == 0 else 0.152
		var from: float = 0.0 if part == 0 else -0.02
		var to: float = RIDGE_CAP_LENGTH if part == 0 else 0.05
		var first: int = _canvas.paint.vertices.size()
		for side: int in SIDES + 1:
			var angle: float = PI * side / SIDES
			var normal: Vector3 = Vector3(0.0, sin(angle), cos(angle))
			for x: float in [from, to] as Array[float]:
				_canvas.paint.add_vertex(
					Vector3(x, normal.y * radius * 0.85 - 0.045, normal.z * radius), normal, Vector2.ZERO,
					Color.WHITE
				)
		for side: int in SIDES:
			var a: int = first + side * 2
			_canvas.paint.add_triangle(a, a + 2, a + 3)
			_canvas.paint.add_triangle(a, a + 3, a + 1)


func _add_chimney_hood() -> void:
	const SHEET: Color = Color(0.5, 0.51, 0.52)
	for x: float in [-0.24, 0.24] as Array[float]:
		for z: float in [-0.18, 0.18] as Array[float]:
			_box(Vector3(x, 0.12, z), Vector3(0.012, 0.13, 0.012), SHEET)
	const STEPS: int = 6
	for step: int in STEPS:
		var low: float = -0.34 + 0.68 * step / STEPS
		var high: float = low + 0.68 / STEPS
		var a: Vector3 = Vector3(low, 0.25 + 0.1 * cos(low * 4.0), 0.0)
		var b: Vector3 = Vector3(high, 0.25 + 0.1 * cos(high * 4.0), 0.0)
		var side: Vector3 = Vector3(0.0, 0.0, 0.28)
		_canvas.paint.add_quad(a - side, b - side, b + side, a + side, Rect2(0, 0, 1, 1), SHEET)
		_canvas.paint.add_quad(b - side, a - side, a + side, b + side, Rect2(0, 0, 1, 1), SHEET * 0.7)


func _add_flue() -> void:
	const STEEL: Color = Color(0.68, 0.69, 0.7)
	_tube(Vector3(0, -0.4, 0), Vector3(0, FLUE_HEIGHT, 0), 0.1, 12, STEEL)
	_tube(Vector3(0, FLUE_HEIGHT + 0.06, 0), Vector3(0, FLUE_HEIGHT + 0.12, 0), 0.15, 12, STEEL)
	_canvas.paint.add_tube(
		Vector3(0, FLUE_HEIGHT + 0.12, 0), Vector3(0, FLUE_HEIGHT + 0.2, 0), 0.15, 0.01, 12, STEEL
	)
	_box(Vector3(0, FLUE_HEIGHT + 0.03, 0), Vector3(0.012, 0.04, 0.09), STEEL)


## Schneefanggitter: x läuft an der Traufe entlang, y steht senkrecht zur Dachfläche.
func _add_snow_guard() -> void:
	const RODS: int = 8
	for level: float in [0.03, 0.2] as Array[float]:
		_tube(Vector3(0.0, level, 0.0), Vector3(1.0, level, 0.0), 0.011, 4, Color.WHITE)
	for rod: int in RODS:
		var x: float = (rod + 0.5) / RODS
		_tube(Vector3(x, 0.02, 0.0), Vector3(x, 0.2, 0.0), 0.008, 3, Color.WHITE)
	_box(Vector3(0.5, 0.1, -0.09), Vector3(0.012, 0.006, 0.12), Color.WHITE)


## Ausgefahrene Markise, 1 m breit und 1,9 m tief.
func _add_awning() -> void:
	const STRIPES: int = 6
	const DROP: float = 0.55
	const DEPTH: float = 1.9
	_box(Vector3(0.5, 0.03, 0.07), Vector3(0.5, 0.06, 0.07), Color(0.85, 0.85, 0.84))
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


func _add_bench() -> void:
	const WOOD: Color = Color(0.5, 0.34, 0.2)
	for z: float in [0.16, 0.27, 0.38] as Array[float]:
		_box(Vector3(0.0, 0.44, z), Vector3(0.75, 0.018, 0.048), WOOD)
	for y: float in [0.62, 0.76] as Array[float]:
		_box(Vector3(0.0, y, 0.07), Vector3(0.75, 0.048, 0.015), WOOD)
	for x: float in [-0.6, 0.6] as Array[float]:
		_box(Vector3(x, 0.21, 0.36), Vector3(0.03, 0.21, 0.03), WOOD * 0.8)
		_box(Vector3(x, 0.41, 0.1), Vector3(0.03, 0.41, 0.03), WOOD * 0.8)
