class_name FencePanels
extends RefCounted
## Vorgefertigte Zaunfelder und Pfosten für [PlotKit]. Ein Feld beginnt im Ursprung, verläuft
## nach +x und ist [constant LENGTH] lang und [constant HEIGHT] hoch; die Farbe kommt vom Exemplar.

const LENGTH: float = 2.2
## So viele Pfosten stehen in einer Reihe aus [method add_post_row] höchstens.
const ROW: int = 4
const HEIGHT: float = 0.9
const PICKET_HEADS: int = 3

const _WHITE: Color = Color.WHITE

var canvas: PlotCanvas


## [param is_coarse]: schlichte Fassung für die Ferne, samt dem Pfosten am Anfang des Felds.
func _init(is_coarse: bool) -> void:
	canvas = PlotCanvas.new(Vector3.ZERO, is_coarse)


## Verschiebt die Brettertextur so, dass eine Latte innerhalb eines Bretts liegt.
static func board(number: int) -> float:
	const BOARDS: float = 14.0
	return ((number * 5 % 14) / BOARDS + 0.012) / 7.0


## Lattenzaun mit spitzen, runden oder flachen Köpfen.
func add_pickets(head: int) -> void:
	const PITCH: float = 0.1375
	_add_far_post(0.045, HEIGHT * 1.07)
	for share: float in [0.2, 0.78] as Array[float]:
		canvas.beam(
			Vector3(0.0, HEIGHT * share, -0.03), Vector3(LENGTH, HEIGHT * share, -0.03), Vector3.BACK,
			Vector2(0.016, 0.035), _WHITE, BuildingStyle.Layer.WOOD, board(head)
		)
	var count: int = roundi(LENGTH / PITCH)
	for number: int in count:
		_add_picket((number + 0.5) * LENGTH / count, head, number)


func _add_picket(x: float, head: int, number: int) -> void:
	const HALF: float = 0.043
	var shape: PackedVector2Array = [Vector2(-HALF, 0.0), Vector2(-HALF, HEIGHT)]
	match head:
		0:
			shape = [Vector2(-HALF, 0.0), Vector2(-HALF, HEIGHT - HALF * 1.3), Vector2(0.0, HEIGHT)]
			shape.append(Vector2(HALF, HEIGHT - HALF * 1.3))
		1:
			shape = [
				Vector2(-HALF, 0.0), Vector2(-HALF, HEIGHT - HALF),
				Vector2(-HALF * 0.5, HEIGHT - HALF * 0.2), Vector2(HALF * 0.5, HEIGHT - HALF * 0.2),
				Vector2(HALF, HEIGHT - HALF)
			]
		_:
			shape.append(Vector2(HALF, HEIGHT))
	shape.append(Vector2(HALF, 0.0))
	var shade: float = 0.88 + 0.12 * ((number * 37) % 11) / 10.0
	_add_plate(x, 0.011, shape, Color(shade, shade, shade))
	canvas.finish(BuildingStyle.Layer.WOOD, board(number))


## Flache Platte: Vorder- und Rückseite sowie alle Kanten außer der untersten.
func _add_plate(x: float, half_depth: float, shape: PackedVector2Array, color: Color) -> void:
	var target: SurfaceBuilder = canvas.solid
	if canvas.is_coarse:
		shape = [
			Vector2(shape[0].x, 0.0), Vector2(shape[0].x, HEIGHT * 0.96), Vector2(shape[-1].x, HEIGHT * 0.96),
			Vector2(shape[-1].x, 0.0)
		]
	var count: int = shape.size()
	for face: float in [1.0, -1.0] as Array[float]:
		var first: int = target.vertices.size()
		for point: Vector2 in shape:
			target.add_vertex(
				Vector3(x + point.x, point.y, half_depth * face), Vector3(0.0, 0.0, face),
				Vector2(point.x + 0.05, point.y), color
			)
		for corner: int in range(1, count - 1):
			if face > 0.0:
				target.add_triangle(first, first + corner, first + corner + 1)
			else:
				target.add_triangle(first, first + corner + 1, first + corner)
	if canvas.is_coarse:
		return
	for corner: int in count - 1:
		var from: Vector3 = Vector3(x + shape[corner].x, shape[corner].y, 0.0)
		var to: Vector3 = Vector3(x + shape[corner + 1].x, shape[corner + 1].y, 0.0)
		var depth: Vector3 = Vector3(0.0, 0.0, half_depth)
		target.add_quad(
			from - depth, to - depth, to + depth, from + depth,
			Rect2(0.02, shape[corner].y, 0.02, shape[corner + 1].y - shape[corner].y), color
		)


## Metallzaun aus dünnen Stäben, schlicht oder mit überstehenden Spitzen.
func add_bars(is_ornate: bool) -> void:
	const PITCH: float = 0.1158
	const RADIUS: float = 0.0075
	_add_far_post(0.025, HEIGHT * 1.05)
	var rail_top: float = HEIGHT - (0.14 if is_ornate else 0.03)
	for height: float in [0.04, rail_top] as Array[float]:
		canvas.painted_box(
			Vector3(LENGTH * 0.5, height, 0.0),
			Basis.from_scale(Vector3(LENGTH * 0.5, 0.012, 0.018)), _WHITE
		)
	# In der Ferne steht ein doppelt so breiter Stab für zwei.
	var merged: int = 2 if canvas.is_coarse else 1
	var count: int = floori(roundi(LENGTH / PITCH) / float(merged))
	for number: int in count:
		var x: float = (number + 0.5) * LENGTH / count
		var top: float = HEIGHT - (0.06 if number % 2 == 1 else 0.0) if is_ornate else rail_top
		canvas.tube(Vector3(x, 0.0, 0.0), Vector3(x, top, 0.0), RADIUS * merged, 4, _WHITE)


## Sichtschutz aus liegenden oder stehenden Brettern.
func add_screen(is_lying: bool) -> void:
	const FOOT: float = 0.04
	_add_far_post(0.045, HEIGHT * 1.02)
	for face: float in [1.0, -1.0] as Array[float]:
		var from: Vector3 = Vector3(0.0 if face > 0.0 else LENGTH, 0.0, 0.018 * face)
		var to: Vector3 = Vector3(LENGTH if face > 0.0 else 0.0, 0.0, 0.018 * face)
		var first: int = canvas.solid.vertices.size()
		canvas.wall_face(from, to, FOOT, HEIGHT, 0.0, _WHITE)
		for corner: int in range(first, first + 4):
			# Das Feld wird meist doppelt so hoch gestreckt.
			var uv: Vector2 = canvas.solid.uvs[corner] * Vector2(1.0, 2.0)
			canvas.solid.uvs[corner] = Vector2(uv.y, uv.x) if is_lying else uv
	canvas.finish(BuildingStyle.Layer.WOOD, 0.0)
	for level: float in [FOOT, HEIGHT] as Array[float]:
		canvas.beam(
			Vector3(0.0, level, 0.0), Vector3(LENGTH, level, 0.0), Vector3.BACK, Vector2(0.035, 0.015),
			_WHITE, BuildingStyle.Layer.WOOD, board(3)
		)


## Pfosten von y = 0 bis 1, Querschnitt in Metern.
func add_timber_post() -> void:
	canvas.block(
		Vector3(0.0, 0.5, 0.0), Basis.from_scale(Vector3(0.045, 0.5, 0.045)), _WHITE,
		BuildingStyle.Layer.WOOD, board(5)
	)


func add_steel_post() -> void:
	canvas.painted_box(Vector3(0.0, 0.5, 0.0), Basis.from_scale(Vector3(0.025, 0.5, 0.025)), _WHITE)


func add_round_post() -> void:
	canvas.tube(Vector3.ZERO, Vector3.UP, 0.021, 6, _WHITE)


## Mehrere runde Pfosten im Abstand [constant LENGTH] auf einmal, nur für die Ferne.
func add_post_row(count: int) -> void:
	for number: int in count:
		var foot: Vector3 = Vector3(number * LENGTH, 0.0, 0.0)
		canvas.tube(foot, foot + Vector3.UP, 0.021, 6, _WHITE)


func _add_far_post(half: float, top: float) -> void:
	if canvas.is_coarse:
		canvas.painted_box(
			Vector3(0.0, top * 0.5, 0.0), Basis.from_scale(Vector3(half, top * 0.5, half)), _WHITE
		)
