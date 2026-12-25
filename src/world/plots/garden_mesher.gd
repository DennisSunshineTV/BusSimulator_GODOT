class_name GardenMesher
extends RefCounted
## Gegenstände auf Grundstücken: Mülltonnen, Gartenmöbel, Spielgeräte, Brennholz. Jeder steht
## für [PlotKit] einzeln im Ursprung.

const _WOOD: Color = Color(0.5, 0.36, 0.23)
const _STEEL: Color = Color(0.55, 0.57, 0.58)
const _LIDS: Array[Color] = [
	Color(0.13, 0.14, 0.14), Color(0.08, 0.2, 0.42), Color(0.72, 0.56, 0.06), Color(0.3, 0.2, 0.12)
]

var _canvas: PlotCanvas
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


## [param is_coarse]: schlichte Fassung für die Ferne.
static func build(thing: Plot.Thing, look: int, is_coarse: bool = false) -> PlotCanvas:
	var mesher: GardenMesher = GardenMesher.new()
	mesher._canvas = PlotCanvas.new(Vector3.ZERO, is_coarse)
	mesher._random.seed = hash(thing * 31 + look)
	mesher._add(thing, look)
	return mesher._canvas


func _add(thing: Plot.Thing, look: int) -> void:
	const place: Transform3D = Transform3D.IDENTITY
	match thing:
		Plot.Thing.BIN:
			_add_bin(place, look)
		Plot.Thing.TABLE:
			_add_table(place)
		Plot.Thing.SWING:
			_add_swing(place)
		Plot.Thing.TRAMPOLINE:
			_add_trampoline(place)
		Plot.Thing.WASHING_LINE:
			_add_washing_line(place)
		Plot.Thing.WOOD_STACK:
			_add_wood_stack(place)
		Plot.Thing.GREENHOUSE:
			_add_greenhouse(place)
		Plot.Thing.LANTERN:
			_add_lantern(place)
		Plot.Thing.MAILBOX:
			_add_mailbox(place)
		Plot.Thing.RAIN_BARREL:
			_add_rain_barrel(place)
		Plot.Thing.SANDBOX:
			_add_sandbox(place)


func _box(place: Transform3D, center: Vector3, half: Vector3, color: Color) -> void:
	_canvas.painted_box(place * center, place.basis * Basis.from_scale(half), color)


func _timber(place: Transform3D, center: Vector3, half: Vector3, color: Color) -> void:
	_canvas.block(
		place * center, place.basis * Basis.from_scale(half), color, BuildingStyle.Layer.WOOD,
		0.012 / 7.0
	)


func _tube(place: Transform3D, from: Vector3, to: Vector3, radius: float, color: Color) -> void:
	_canvas.tube(place * from, place * to, radius, 6, color)


## Vierkantiger Behälter, der sich nach unten verjüngt.
func _taper(
	place: Transform3D, low: Vector2, high: Vector2, from: float, to: float, color: Color
) -> void:
	var corners: Array[Vector2] = [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]
	for side: int in 4:
		var a: Vector2 = corners[side]
		var b: Vector2 = corners[(side + 1) % 4]
		var points: PackedVector3Array = [
			Vector3(a.x * high.x, to, a.y * high.y), Vector3(b.x * high.x, to, b.y * high.y),
			Vector3(b.x * low.x, from, b.y * low.y), Vector3(a.x * low.x, from, a.y * low.y)
		]
		for index: int in 4:
			points[index] = place * points[index] - _canvas.origin
		_canvas.paint.add_quad(points[0], points[1], points[2], points[3], Rect2(0, 0, 1, 1), color)


## Zweirädrige 120-Liter-Tonne; die Deckelfarbe nennt die Müllart.
func _add_bin(place: Transform3D, look: int) -> void:
	var body: Color = Color(0.15, 0.16, 0.16)
	var lid: Color = _LIDS[look % _LIDS.size()]
	_taper(place, Vector2(0.19, 0.21), Vector2(0.24, 0.27), 0.05, 0.86, body)
	_box(place, Vector3(0.0, 0.875, 0.0), Vector3(0.255, 0.02, 0.285), lid)
	_box(place, Vector3(0.0, 0.91, -0.03), Vector3(0.21, 0.025, 0.2), lid)
	_box(place, Vector3(0.0, 0.85, -0.3), Vector3(0.2, 0.018, 0.02), body)
	for side: float in [-1.0, 1.0] as Array[float]:
		_tube(
			place, Vector3(side * 0.2, 0.1, -0.2), Vector3(side * 0.25, 0.1, -0.2), 0.1,
			Color(0.05, 0.05, 0.05)
		)


func _add_table(place: Transform3D) -> void:
	var color: Color = _WOOD if _random.randf() < 0.6 else Color(0.82, 0.82, 0.8)
	_timber(place, Vector3(0.0, 0.73, 0.0), Vector3(0.72, 0.018, 0.42), color)
	for x: float in [-0.62, 0.62] as Array[float]:
		for z: float in [-0.33, 0.33] as Array[float]:
			_timber(place, Vector3(x, 0.36, z), Vector3(0.028, 0.36, 0.028), color)
	for x: float in [-0.36, 0.36] as Array[float]:
		for side: float in [-1.0, 1.0] as Array[float]:
			_add_chair(place * Transform3D(
				Basis(Vector3.UP, 0.0 if side > 0.0 else PI).rotated(
					Vector3.UP, _random.randf_range(-0.2, 0.2)
				), Vector3(x, 0.0, side * 0.72)
			), color)
	if _random.randf() < 0.4:
		_add_parasol(place)


func _add_chair(place: Transform3D, color: Color) -> void:
	_timber(place, Vector3(0.0, 0.44, 0.0), Vector3(0.23, 0.015, 0.22), color)
	_timber(place, Vector3(0.0, 0.72, 0.22), Vector3(0.23, 0.17, 0.014), color)
	if _canvas.is_coarse:
		return
	for x: float in [-0.2, 0.2] as Array[float]:
		_timber(place, Vector3(x, 0.22, -0.19), Vector3(0.018, 0.22, 0.018), color)
		_timber(place, Vector3(x, 0.36, 0.21), Vector3(0.018, 0.36, 0.018), color)


## Zugeklappter Sonnenschirm in der Tischmitte.
func _add_parasol(place: Transform3D) -> void:
	const FABRICS: Array[Color] = [
		Color(0.8, 0.77, 0.68), Color(0.55, 0.12, 0.1), Color(0.16, 0.32, 0.22), Color(0.75, 0.6, 0.2)
	]
	var fabric: Color = FABRICS[_random.randi_range(0, FABRICS.size() - 1)]
	_tube(place, Vector3.ZERO, Vector3(0.0, 2.45, 0.0), 0.022, _STEEL)
	_canvas.paint.add_tube(
		place * Vector3(0.0, 1.2, 0.0) - _canvas.origin, place * Vector3(0.0, 2.4, 0.0) - _canvas.origin,
		0.13, 0.03, 8, fabric
	)


func _add_swing(place: Transform3D) -> void:
	var color: Color = _WOOD if _random.randf() < 0.6 else Color(0.14, 0.3, 0.45)
	for side: float in [-1.0, 1.0] as Array[float]:
		for foot: float in [-0.85, 0.85] as Array[float]:
			_tube(place, Vector3(side * 1.45, 0.0, foot), Vector3(side * 1.2, 2.15, 0.0), 0.04, color)
		var seat: Vector3 = Vector3(side * 0.55, 0.45, 0.0)
		_box(place, seat, Vector3(0.22, 0.014, 0.08), Color(0.6, 0.1, 0.08))
		for rope: float in [-0.2, 0.2] as Array[float]:
			_tube(
				place, seat + Vector3(rope, 0.0, 0.0), Vector3(seat.x + rope, 2.12, 0.0), 0.006,
				Color(0.75, 0.72, 0.62)
			)
	_tube(place, Vector3(-1.25, 2.15, 0.0), Vector3(1.25, 2.15, 0.0), 0.045, color)


func _add_trampoline(place: Transform3D) -> void:
	const RADIUS: float = 1.5
	const TOP: float = 0.72
	var sides: int = 8 if _canvas.is_coarse else 16
	var pad: Color = Color(0.09, 0.22, 0.45) if _random.randf() < 0.6 else Color(0.12, 0.32, 0.16)
	var paint: SurfaceBuilder = _canvas.paint
	var up: Vector3 = Vector3.UP
	var center: int = paint.add_vertex(
		place * Vector3(0.0, TOP - 0.03, 0.0) - _canvas.origin, up, Vector2.ZERO, Color(0.05, 0.05, 0.05)
	)
	for side: int in sides + 1:
		var angle: float = TAU * side / sides
		var rim: Vector3 = Vector3(sin(angle), 0.0, cos(angle))
		paint.add_vertex(
			place * (rim * (RADIUS - 0.28) + up * (TOP - 0.03)) - _canvas.origin, up, Vector2.ZERO,
			Color(0.05, 0.05, 0.05)
		)
		paint.add_vertex(place * (rim * (RADIUS - 0.28) + up * TOP) - _canvas.origin, up, Vector2.ZERO, pad)
		paint.add_vertex(place * (rim * RADIUS + up * TOP) - _canvas.origin, up, Vector2.ZERO, pad)
	for side: int in sides:
		var at: int = center + 1 + side * 3
		paint.add_triangle(center, at + 3, at)
		paint.add_triangle(at + 1, at + 4, at + 5)
		paint.add_triangle(at + 1, at + 5, at + 2)
	for pole: int in 6:
		var angle: float = TAU * pole / 6.0
		var rim: Vector3 = Vector3(sin(angle), 0.0, cos(angle)) * RADIUS
		var next: Vector3 = Vector3(sin(angle + TAU / 6.0), 0.0, cos(angle + TAU / 6.0)) * RADIUS
		_tube(place, rim, rim + up * 2.35, 0.02, _STEEL)
		var from: Vector3 = place * rim - _canvas.origin
		var to: Vector3 = place * next - _canvas.origin
		_canvas.wire.add_quad(
			from + up * 2.3, to + up * 2.3, to + up * TOP, from + up * TOP,
			Rect2(0.0, 1.6, from.distance_to(to), -1.6), Color(0.06, 0.06, 0.07, 0.0)
		)


## Wäschespinne; manchmal hängt Wäsche daran.
func _add_washing_line(place: Transform3D) -> void:
	const CLOTHS: Array[Color] = [
		Color(0.85, 0.85, 0.83), Color(0.3, 0.42, 0.6), Color(0.62, 0.2, 0.2), Color(0.8, 0.74, 0.6)
	]
	_tube(place, Vector3.ZERO, Vector3(0.0, 1.75, 0.0), 0.024, _STEEL)
	for arm: int in 4:
		var out: Vector3 = Vector3.BACK.rotated(Vector3.UP, TAU * arm / 4.0)
		var next: Vector3 = Vector3.BACK.rotated(Vector3.UP, TAU * (arm + 1) / 4.0)
		_tube(place, Vector3(0.0, 1.1, 0.0), out * 1.35 + Vector3.UP * 1.85, 0.012, _STEEL)
		for ring: float in [0.55, 0.8, 1.05, 1.3] as Array[float]:
			var height: Vector3 = Vector3.UP * lerpf(1.42, 1.84, (ring - 0.55) / 0.75)
			_canvas.tube(
				place * (out * ring + height), place * (next * ring + height), 0.003, 3,
				Color(0.8, 0.82, 0.8)
			)
		if _random.randf() < 0.35:
			var line: Vector3 = Vector3.UP * 1.83
			for cloth: int in 3:
				var middle: Vector3 = (out * 1.28).lerp(next * 1.28, 0.22 + cloth * 0.28) + line
				var along: Vector3 = (next - out).normalized()
				var drop: float = _random.randf_range(0.25, 0.45)
				_canvas.painted_box(
					place * (middle + Vector3.DOWN * drop),
					place.basis * Basis(
						along * _random.randf_range(0.14, 0.24), Vector3.UP * drop,
						along.cross(Vector3.UP) * 0.006
					), CLOTHS[_random.randi_range(0, CLOTHS.size() - 1)]
				)


## Gestapelte Scheite unter einem Blech.
func _add_wood_stack(place: Transform3D) -> void:
	const PITCH: float = 0.15
	const DEPTH: float = 0.24
	const LOG_SIDES: int = 6
	if _canvas.is_coarse:
		# Scheite und dunkle Fugen als mittlerer Farbton.
		_box(place, Vector3(0.0, 0.56, 0.0), Vector3(0.98, 0.54, DEPTH), Color(0.6, 0.46, 0.31))
		_box(place, Vector3(0.0, 1.13, 0.03), Vector3(1.12, 0.015, DEPTH + 0.12), Color(0.42, 0.43, 0.44))
		return
	for row: int in 7:
		for column: int in 13 - row % 2:
			var center: Vector3 = Vector3(
				(column - 6.0 + (row % 2) * 0.5) * PITCH, 0.12 + row * PITCH * 0.87, 0.0
			)
			var shade: float = _random.randf_range(0.8, 1.15)
			var radius: float = PITCH * _random.randf_range(0.44, 0.52)
			for face: float in [-1.0, 1.0] as Array[float]:
				var end: Transform3D = place * Transform3D(
					Basis(Vector3.UP, 0.0 if face > 0.0 else PI).rotated(
						Vector3.UP, 0.0
					), center + Vector3(0.0, 0.0, face * (DEPTH + _random.randf_range(-0.02, 0.02)))
				)
				end.origin -= _canvas.origin
				ShapeKit.disc(
					_canvas.paint, end, radius, LOG_SIDES,
					Color(0.66 * shade, 0.5 * shade, 0.33 * shade)
				)
	_box(place, Vector3(0.0, 0.55, 0.0), Vector3(0.95, 0.5, DEPTH - 0.03), Color(0.25, 0.18, 0.13))
	_box(place, Vector3(0.0, 1.13, 0.03), Vector3(1.12, 0.015, DEPTH + 0.12), Color(0.42, 0.43, 0.44))
	for x: float in [-1.02, 1.02] as Array[float]:
		_timber(place, Vector3(x, 0.55, 0.0), Vector3(0.04, 0.56, DEPTH), _WOOD * 0.8)


func _add_greenhouse(place: Transform3D) -> void:
	const HALF: Vector2 = Vector2(0.98, 1.5)
	const EAVES: float = 1.55
	const RIDGE: float = 2.1
	var frame: Color = Color(0.68, 0.7, 0.71)
	for x: float in [-HALF.x, HALF.x] as Array[float]:
		for bay: int in 5:
			var z: float = lerpf(-HALF.y, HALF.y, bay / 4.0)
			_tube(place, Vector3(x, 0.0, z), Vector3(x, EAVES, z), 0.014, frame)
			_tube(place, Vector3(x, EAVES, z), Vector3(0.0, RIDGE, z), 0.014, frame)
		_tube(place, Vector3(x, EAVES, -HALF.y), Vector3(x, EAVES, HALF.y), 0.018, frame)
		_tube(place, Vector3(x, 0.03, -HALF.y), Vector3(x, 0.03, HALF.y), 0.022, frame)
		_glass(place, Vector3(x, 0.0, 0.0), Vector3(0.0, 0.0, HALF.y), Vector3(0.0, EAVES, 0.0))
		_glass(
			place, Vector3(x, EAVES, 0.0), Vector3(0.0, 0.0, HALF.y), Vector3(-x, RIDGE - EAVES, 0.0)
		)
	_tube(place, Vector3(0.0, RIDGE, -HALF.y), Vector3(0.0, RIDGE, HALF.y), 0.018, frame)
	for z: float in [-HALF.y, HALF.y] as Array[float]:
		_glass(place, Vector3(0.0, 0.0, z), Vector3(HALF.x, 0.0, 0.0), Vector3(0.0, EAVES, 0.0))
		_tube(place, Vector3(-HALF.x, EAVES, z), Vector3(HALF.x, EAVES, z), 0.014, frame)


## Scheibe um die Mitte ihrer Unterkante, von beiden Seiten sichtbar.
func _glass(place: Transform3D, foot: Vector3, half: Vector3, up: Vector3) -> void:
	var points: PackedVector3Array = [foot - half + up, foot + half + up, foot + half, foot - half]
	for index: int in 4:
		points[index] = place * points[index] - _canvas.origin
	_canvas.glass.add_quad(points[0], points[1], points[2], points[3], Rect2(0, 0, 1, 1))
	_canvas.glass.add_quad(points[1], points[0], points[3], points[2], Rect2(0, 0, 1, 1))


func _add_lantern(place: Transform3D) -> void:
	var color: Color = Color(0.08, 0.09, 0.09)
	_tube(place, Vector3.ZERO, Vector3(0.0, 1.0, 0.0), 0.028, color)
	_box(place, Vector3(0.0, 1.26, 0.0), Vector3(0.1, 0.015, 0.1), color)
	_box(place, Vector3(0.0, 1.0, 0.0), Vector3(0.08, 0.012, 0.08), color)
	_canvas.lens.add_box(
		place * Vector3(0.0, 1.13, 0.0) - _canvas.origin,
		place.basis * Basis.from_scale(Vector3(0.06, 0.11, 0.06))
	)


func _add_mailbox(place: Transform3D) -> void:
	var color: Color = Color(0.75, 0.76, 0.76) if _random.randf() < 0.5 else Color(0.14, 0.15, 0.16)
	_tube(place, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0), 0.024, _STEEL)
	_box(place, Vector3(0.0, 1.15, 0.0), Vector3(0.18, 0.16, 0.055), color)
	_box(place, Vector3(0.0, 1.26, 0.058), Vector3(0.14, 0.016, 0.004), Color(0.04, 0.04, 0.04))


func _add_rain_barrel(place: Transform3D) -> void:
	var local: Transform3D = place
	local.origin -= _canvas.origin
	var profile: PackedVector2Array = [
		Vector2(0.0, 0.94), Vector2(0.3, 0.92), Vector2(0.32, 0.88), Vector2(0.31, 0.6), Vector2(0.29, 0.3),
		Vector2(0.25, 0.0)
	]
	if _canvas.is_coarse:
		profile = [Vector2(0.0, 0.94), Vector2(0.32, 0.9), Vector2(0.25, 0.0)]
	ShapeKit.lathe(_canvas.paint, local, profile, 12, Color(0.1, 0.24, 0.15))


func _add_sandbox(place: Transform3D) -> void:
	for side: int in 4:
		var turn: Transform3D = place * Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3.ZERO)
		_timber(turn, Vector3(0.0, 0.12, 0.82), Vector3(0.86, 0.12, 0.05), _WOOD)
	_box(place, Vector3(0.0, 0.1, 0.0), Vector3(0.78, 0.04, 0.78), Color(0.78, 0.68, 0.5))
