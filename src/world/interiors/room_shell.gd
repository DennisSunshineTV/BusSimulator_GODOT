class_name RoomShell
extends RefCounted
## Boden, Decke, Wände, Laibungen und Fenster eines begehbaren Raums.

const _SKIRTING: float = 0.09
const _FRAME: float = 0.06
## So tief sitzt der Rahmen hinter der Außenfläche.
const _FRAME_DEPTH: float = 0.16
const _WHITE: Color = Color(0.86, 0.86, 0.84)
const _DARK: Color = Color(0.17, 0.18, 0.19)

var _canvas: InteriorCanvas
var _plan: InteriorPlan
var _style: RoomStyle


static func build(canvas: InteriorCanvas, plan: InteriorPlan, style: RoomStyle) -> void:
	var shell: RoomShell = RoomShell.new()
	shell._canvas = canvas
	shell._plan = plan
	shell._style = style
	shell._add_floor()
	for edge: int in plan.room.size():
		shell._add_wall(edge)
	for gap: InteriorPlan.Gap in plan.gaps:
		shell._add_reveal(gap)
		if not gap.is_door:
			shell._add_window(gap)


static func lift(at: Vector2, height: float) -> Vector3:
	return Vector3(at.x, height, -at.y)


func _add_floor() -> void:
	var solid: SurfaceBuilder = _canvas.solid
	var flat: Transform3D = Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3.ZERO)
	solid.add_polygon(_plan.room, flat, _style.floor_color)
	_canvas.finish(_style.floor_look, _style.floor_gloss)
	var mirrored: PackedVector2Array = []
	for corner: Vector2 in _plan.room:
		mirrored.append(Vector2(corner.x, -corner.y))
	var above: Transform3D = Transform3D(
		Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3.UP * _plan.height
	)
	solid.add_polygon(mirrored, above, _style.ceiling_color)
	_canvas.finish(_style.ceiling_look, 0.1)


## Wand als Raster aus Feldern zwischen den Kanten aller Durchbrüche.
func _add_wall(edge: int) -> void:
	var a: Vector2 = _plan.wall_from(edge)
	var b: Vector2 = _plan.wall_to(edge)
	var along: Vector2 = (b - a).normalized()
	var length: float = a.distance_to(b)
	var holes: Array[Rect2] = []
	var columns: Array[float] = [0.0, length]
	for gap: InteriorPlan.Gap in _plan.gaps:
		if gap.edge != edge:
			continue
		var one: float = (gap.from - a).dot(along)
		var two: float = (gap.to - a).dot(along)
		holes.append(Rect2(minf(one, two), gap.low, absf(two - one), gap.high - gap.low))
		columns.append_array([minf(one, two), maxf(one, two)])
	columns.sort()
	for index: int in columns.size() - 1:
		var left: float = columns[index]
		var right: float = columns[index + 1]
		if right - left < 0.002:
			continue
		var middle: float = (left + right) * 0.5
		var rows: Array[float] = [0.0, _plan.height]
		for hole: Rect2 in holes:
			if middle > hole.position.x and middle < hole.end.x:
				rows.append_array([hole.position.y, minf(hole.end.y, _plan.height)])
		rows.sort()
		for row: int in range(0, rows.size() - 1, 2):
			_add_field(edge, a + along * left, a + along * right, left, right, rows[row], rows[row + 1])


func _add_field(
	edge: int, from: Vector2, to: Vector2, left: float, right: float, low: float, high: float
) -> void:
	if high - low < 0.002:
		return
	var inward: Vector2 = _plan.inward(edge)
	var normal: Vector3 = Vector3(inward.x, 0.0, -inward.y)
	var split: float = _style.dado_height
	if split > low and split < high:
		_quad(from, to, left, right, low, split, normal, _style.dado_color, _style.dado_look, _style.dado_gloss)
		_quad(from, to, left, right, split, high, normal, _style.wall_color, _style.wall_look, 0.12)
	elif high <= split:
		_quad(from, to, left, right, low, high, normal, _style.dado_color, _style.dado_look, _style.dado_gloss)
	else:
		_quad(from, to, left, right, low, high, normal, _style.wall_color, _style.wall_look, 0.12)
	if low < 0.01 and high > _SKIRTING:
		var middle: Vector3 = lift((from + to) * 0.5, _SKIRTING * 0.5) + normal * 0.008
		var direction: Vector3 = Vector3(to.x - from.x, 0.0, from.y - to.y) * 0.5
		_canvas.solid.add_box(
			middle, Basis(direction, Vector3.UP * _SKIRTING * 0.5, normal * 0.008 * _handed(direction, normal)),
			_style.skirting_color, SurfaceBuilder.BELOW
		)
		_canvas.finish(InteriorCanvas.Look.PAINT, 0.4)


static func _handed(right: Vector3, out: Vector3) -> float:
	return 1.0 if right.cross(Vector3.UP).dot(out) > 0.0 else -1.0


func _quad(
	from: Vector2, to: Vector2, left: float, right: float, low: float, high: float, normal: Vector3,
	color: Color, look: InteriorCanvas.Look, gloss: float
) -> void:
	var a: Vector3 = lift(from, high)
	var b: Vector3 = lift(to, high)
	var c: Vector3 = lift(to, low)
	var d: Vector3 = lift(from, low)
	if (c - a).cross(b - a).dot(normal) > 0.0:
		_canvas.solid.add_quad(a, b, c, d, Rect2(left, high, right - left, low - high), color)
	else:
		_canvas.solid.add_quad(b, a, d, c, Rect2(right, high, left - right, low - high), color)
	_canvas.finish(look, gloss)


## Bezug auf der Außenfläche: x nach rechts von außen gesehen, z nach draußen.
static func frame_of(gap: InteriorPlan.Gap) -> Transform3D:
	var right: Vector3 = (lift(gap.to, 0.0) - lift(gap.from, 0.0)).normalized()
	return Transform3D(
		Basis(right, Vector3.UP, right.cross(Vector3.UP)), lift((gap.from + gap.to) * 0.5, gap.low)
	)


func _add_reveal(gap: InteriorPlan.Gap) -> void:
	var at: Transform3D = frame_of(gap)
	var half: float = gap.width() * 0.5
	var height: float = gap.high - gap.low
	var deep: float = InteriorPlan.WALL
	var middle: float = -deep * 0.5
	const THIN: float = 0.01
	var color: Color = _style.wall_color
	for side: float in [-1.0, 1.0] as Array[float]:
		_canvas.box(
			at, Vector3(side * (half + THIN * 0.5 - 0.002), height * 0.5, middle), Vector3(THIN, height, deep), color
		)
	_canvas.box(
		at, Vector3(0.0, height + THIN * 0.5 - 0.002, middle), Vector3(half * 2.0, THIN, deep), color,
		InteriorCanvas.Look.PAINT, 0.1, 0
	)
	if gap.is_door:
		_canvas.box(
			at, Vector3(0.0, -0.01, middle + 0.03), Vector3(half * 2.0, 0.024, deep + 0.06), Color(0.42, 0.43, 0.44),
			InteriorCanvas.Look.METAL, 0.5
		)
		return
	# Fensterbank ragt etwas in den Raum.
	_canvas.box(
		at, Vector3(0.0, 0.012, middle - 0.04), Vector3(half * 2.0, 0.024, deep + 0.02), _style.sill_color,
		InteriorCanvas.Look.PAINT, 0.7, 0
	)


func _add_window(gap: InteriorPlan.Gap) -> void:
	var at: Transform3D = frame_of(gap)
	var is_shop: bool = gap.high - gap.low > 1.75
	var color: Color = _DARK if is_shop else _WHITE
	add_frame(_canvas, at, gap.width(), gap.high - gap.low, 1.2, color, _FRAME, -_FRAME_DEPTH)


## Verglaster Rahmen mit Pfosten im Abstand von etwa [param sash] Metern.
static func add_frame(
	canvas: InteriorCanvas, at: Transform3D, width: float, height: float, sash: float, color: Color,
	thickness: float, depth: float
) -> void:
	var half: float = width * 0.5
	for y: float in [thickness * 0.5, height - thickness * 0.5] as Array[float]:
		canvas.box(at, Vector3(0.0, y, depth), Vector3(width, thickness, 0.06), color, InteriorCanvas.Look.PAINT, 0.5, 0)
	var count: int = maxi(1, roundi(width / sash))
	for post: int in count + 1:
		var x: float = clampf(-half + width * post / count, -half + thickness * 0.5, half - thickness * 0.5)
		canvas.box(
			at, Vector3(x, height * 0.5, depth), Vector3(thickness, height, 0.06), color, InteriorCanvas.Look.PAINT, 0.5, 0
		)
	canvas.pane(at, Vector3(0.0, height * 0.5, depth), Vector3(width - thickness, height - thickness, 0.012))
