class_name RoofParts
extends RefCounted
## Formen von Schüsseln, Antennen, Firstziegeln und Schornsteinzubehör für [BuildingKit].

var _canvas: PartCanvas


func _init(canvas: PartCanvas) -> void:
	_canvas = canvas


func add_chimney_pot() -> void:
	_canvas.tube(Vector3(0, -0.05, 0), Vector3(0, 0.26, 0), 0.11, 10, Color(0.55, 0.33, 0.25))
	_canvas.tube(Vector3(0, 0.22, 0), Vector3(0, 0.29, 0), 0.13, 10, Color(0.5, 0.3, 0.23))


func add_vent_pipe() -> void:
	_canvas.tube(Vector3(0, -0.2, 0), Vector3(0, 0.36, 0), 0.055, 8, Color.WHITE)
	_canvas.tube(Vector3(0, 0.3, 0), Vector3(0, 0.42, 0), 0.08, 8, Color.WHITE)
	_canvas.box(Vector3(0, 0.42, 0), Vector3(0.075, 0.006, 0.075), Color.WHITE)


## Satellitenschüssel; blickt nach +z und um 32° nach oben. Der Mast steht im Ursprung.
func add_dish() -> void:
	const RADIUS: float = 0.4
	var rings: int = 1 if _canvas.is_coarse else 3
	var sides: int = _canvas.paint.round_sides(RADIUS, 14)
	_canvas.tube(Vector3(0, -0.9, 0), Vector3(0, 0.12, 0), 0.022, 6, Color(0.6, 0.61, 0.62))
	var frame: Transform3D = Transform3D(
		Basis(Vector3.RIGHT, deg_to_rad(-32.0)), Vector3(0.0, 0.05, 0.09)
	)
	var first: int = _canvas.paint.vertices.size()
	for ring: int in rings + 1:
		for side: int in sides + 1:
			var radius: float = RADIUS * ring / rings
			var angle: float = TAU * side / sides
			var place: Vector3 = Vector3(cos(angle) * radius, sin(angle) * radius, radius * radius * 0.55)
			var normal: Vector3 = Vector3(-place.x * 1.1, -place.y * 1.1, 1.0).normalized()
			_canvas.paint.add_vertex(frame * place, frame.basis * normal, Vector2.ZERO, Color.WHITE)
	for ring: int in rings:
		for side: int in sides:
			var a: int = first + ring * (sides + 1) + side
			var b: int = a + sides + 1
			_canvas.paint.add_triangle(a, b + 1, b)
			if ring > 0:
				_canvas.paint.add_triangle(a, a + 1, b + 1)
	var focus: Vector3 = frame * Vector3(0.0, -0.12, 0.42)
	_canvas.tube(frame * Vector3(0.0, -RADIUS, 0.09), focus, 0.011, 5, Color(0.55, 0.55, 0.56))
	_canvas.tube(focus + frame.basis.z * 0.05, focus - frame.basis.z * 0.05, 0.03, 8, Color(0.75, 0.75, 0.74))


func add_antenna() -> void:
	const METAL: Color = Color(0.55, 0.56, 0.57)
	_canvas.tube(Vector3(0, -0.3, 0), Vector3(0, 2.3, 0), 0.021, 6, METAL)
	for level: float in [1.55, 2.2] as Array[float]:
		_canvas.tube(Vector3(-0.15, level, 0), Vector3(1.05, level, 0), 0.01, 4, METAL)
		for rod: int in 8:
			var x: float = -0.12 + rod * 0.16
			var half: float = 0.2 - rod * 0.01
			_canvas.tube(Vector3(x, level, -half), Vector3(x, level, half), 0.005, 3, METAL)


## Halbrunder Firstziegel entlang x, vorn mit Wulst über dem Nachbarn.
func add_ridge_cap() -> void:
	const SIDES: int = 5
	for part: int in 2:
		var radius: float = 0.135 if part == 0 else 0.152
		var from: float = 0.0 if part == 0 else -0.02
		var to: float = BuildingKit.RIDGE_CAP_LENGTH if part == 0 else 0.05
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


func add_chimney_hood() -> void:
	const SHEET: Color = Color(0.5, 0.51, 0.52)
	for x: float in [-0.24, 0.24] as Array[float]:
		for z: float in [-0.18, 0.18] as Array[float]:
			_canvas.box(Vector3(x, 0.12, z), Vector3(0.012, 0.13, 0.012), SHEET)
	var steps: int = 2 if _canvas.is_coarse else 6
	for step: int in steps:
		var low: float = -0.34 + 0.68 * step / steps
		var high: float = low + 0.68 / steps
		var a: Vector3 = Vector3(low, 0.25 + 0.1 * cos(low * 4.0), 0.0)
		var b: Vector3 = Vector3(high, 0.25 + 0.1 * cos(high * 4.0), 0.0)
		var side: Vector3 = Vector3(0.0, 0.0, 0.28)
		_canvas.paint.add_quad(a - side, b - side, b + side, a + side, Rect2(0, 0, 1, 1), SHEET * 0.85)


func add_flue() -> void:
	const STEEL: Color = Color(0.68, 0.69, 0.7)
	_canvas.tube(Vector3(0, -0.4, 0), Vector3(0, BuildingKit.FLUE_HEIGHT, 0), 0.1, 12, STEEL)
	_canvas.tube(
		Vector3(0, BuildingKit.FLUE_HEIGHT + 0.06, 0), Vector3(0, BuildingKit.FLUE_HEIGHT + 0.12, 0), 0.15, 12, STEEL
	)
	_canvas.paint.add_tube(
		Vector3(0, BuildingKit.FLUE_HEIGHT + 0.12, 0), Vector3(0, BuildingKit.FLUE_HEIGHT + 0.2, 0), 0.15, 0.01, 12, STEEL
	)
	_canvas.box(Vector3(0, BuildingKit.FLUE_HEIGHT + 0.03, 0), Vector3(0.012, 0.04, 0.09), STEEL)


## Schneefanggitter: x läuft an der Traufe entlang, y steht senkrecht zur Dachfläche.
func add_snow_guard() -> void:
	const RODS: int = 8
	for level: float in [0.03, 0.2] as Array[float]:
		_canvas.tube(Vector3(0.0, level, 0.0), Vector3(1.0, level, 0.0), 0.011, 4, Color.WHITE)
	for rod: int in RODS:
		var x: float = (rod + 0.5) / RODS
		_canvas.tube(Vector3(x, 0.02, 0.0), Vector3(x, 0.2, 0.0), 0.008, 3, Color.WHITE)
	_canvas.box(Vector3(0.5, 0.1, -0.09), Vector3(0.012, 0.006, 0.12), Color.WHITE)
