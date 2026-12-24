class_name BodyPanel
extends RefCounted
## Ein Stück Außenhaut: links, rechts, Front oder Heck.
##
## [code]u[/code] läuft von außen gesehen nach rechts und zählt in Metern, [code]y[/code] ist
## die Höhe über der Fahrbahn. So lassen sich Fenster, Türen und Leuchten als flache
## Rechtecke planen, die sich der Rundung anschmiegen.

enum Face { LEFT, RIGHT, FRONT, REAR }


class Arch:
	extends RefCounted
	var u: float
	var radius: float
	var center_y: float

	func height_at(at: float) -> float:
		return center_y + sqrt(maxf(0.0, radius * radius - (at - u) * (at - u)))


const _CURVE_SAMPLES: int = 44
const _ARCH_SAMPLES: int = 18
const _MERGE: float = 0.0005

var face: Face
var length: float = 0.0
var holes: Array[Rect2] = []
var arches: Array[Arch] = []

var _shape: BodyShape
## Lage der Wagenteilmitte als Station.
var _middle: float
var _plan: PackedVector2Array = []
var _normals: PackedVector2Array = []
var _steps: PackedFloat32Array = []


## Seitenwand zwischen zwei Stationen.
static func side(shape: BodyShape, p_face: Face, from: float, to: float, middle: float) -> BodyPanel:
	var x: float = -BodyShape.HALF_WIDTH if p_face == Face.LEFT else BodyShape.HALF_WIDTH
	var plan: PackedVector2Array = [Vector2(x, from), Vector2(x, to)]
	if p_face == Face.RIGHT:
		plan.reverse()
	return _create(shape, p_face, plan, middle)


## Front oder Heck als Superellipse, tangential an die Seiten anschließend.
static func cap(shape: BodyShape, p_face: Face, end: float, middle: float) -> BodyPanel:
	var is_front: bool = p_face == Face.FRONT
	var depth: float = shape.front_depth if is_front else shape.rear_depth
	var power: float = 2.0 / (shape.front_power if is_front else shape.rear_power)
	var plan: PackedVector2Array = []
	for index: int in _CURVE_SAMPLES + 1:
		var angle: float = PI * index / _CURVE_SAMPLES
		var x: float = signf(cos(angle)) * pow(absf(cos(angle)), power) * BodyShape.HALF_WIDTH
		var bulge: float = depth * (1.0 - pow(sin(angle), power))
		plan.append(Vector2(x, end + bulge) if is_front else Vector2(-x, end - bulge))
	return _create(shape, p_face, plan, middle)


static func _create(
	shape: BodyShape, p_face: Face, plan: PackedVector2Array, middle: float
) -> BodyPanel:
	var panel: BodyPanel = BodyPanel.new()
	panel._shape = shape
	panel.face = p_face
	panel._middle = middle
	panel._plan = plan
	for index: int in plan.size():
		if index > 0:
			panel.length += plan[index].distance_to(plan[index - 1])
		panel._steps.append(panel.length)
		var along: Vector2 = plan[mini(index + 1, plan.size() - 1)] - plan[maxi(index - 1, 0)]
		if p_face >= Face.FRONT and (index == 0 or index == plan.size() - 1):
			along = Vector2(0.0, -1.0 if (index == 0) == (p_face == Face.FRONT) else 1.0)
		panel._normals.append(Vector2(along.y, -along.x).normalized() * -1.0)
	return panel


## u-Wert zu einer Station (Seitenwände).
func at_station(station: float) -> float:
	return absf(station - _plan[0].y)


## u-Wert zu einer Querlage (Front und Heck).
func at_x(x: float) -> float:
	for index: int in _plan.size() - 1:
		var a: Vector2 = _plan[index]
		var b: Vector2 = _plan[index + 1]
		if (x - a.x) * (x - b.x) <= 0.0:
			return lerpf(_steps[index], _steps[index + 1], (x - a.x) / (b.x - a.x))
	return 0.0 if absf(x - _plan[0].x) < absf(x - _plan[-1].x) else length


func station_of(u: float) -> float:
	return _sample(_plan, u).y


func _sample(source: PackedVector2Array, u: float) -> Vector2:
	var index: int = clampi(_steps.bsearch(u) - 1, 0, _steps.size() - 2)
	return source[index].lerp(
		source[index + 1], (u - _steps[index]) / (_steps[index + 1] - _steps[index])
	)


## Punkt der Außenhaut, um [param offset] nach außen versetzt.
func point(u: float, y: float, offset: float = 0.0) -> Vector3:
	var plan: Vector2 = _sample(_plan, u)
	var normal: Vector2 = _sample(_normals, u).normalized()
	var inset: float = _shape.inset(y)
	if face >= Face.FRONT:
		plan = _shrunk(plan, inset) + normal * offset
	else:
		plan += normal * (offset - inset)
	if face == Face.FRONT:
		plan.y += _shape.lean(y, true) * maxf(0.0, -normal.y)
	elif face == Face.REAR:
		plan.y -= _shape.lean(y, false) * maxf(0.0, normal.y)
	return Vector3(plan.x, y, plan.y - _middle)


## Zieht den Grundriss von Front oder Heck zum Dach hin zusammen. Ein Versatz entlang der Normalen
## würde sich an den Ecken falten, weil sie enger gerundet sind als die Dachkante.
func _shrunk(plan: Vector2, inset: float) -> Vector2:
	const DEEPEST: float = 0.85
	var base: float = _plan[0].y
	var depth: float = absf(_plan[floori(_plan.size() * 0.5)].y - base)
	return Vector2(
		plan.x * (1.0 - inset / BodyShape.HALF_WIDTH),
		base + (plan.y - base) * (1.0 - minf(inset, depth * DEEPEST) / depth)
	)


func normal_at(u: float, y: float) -> Vector3:
	const STEP: float = 0.002
	var high: float = minf(y + STEP, _shape.roof)
	var low: float = y - STEP
	if face >= Face.FRONT:
		var left: float = maxf(u - STEP * 2.0, 0.0)
		var right: float = minf(u + STEP * 2.0, length)
		var along: Vector3 = point(right, y) - point(left, y)
		var upward: Vector3 = point(u, high) - point(u, low)
		return along.cross(upward).normalized()
	var plan: Vector2 = _sample(_normals, u).normalized()
	var slope: float = (_shape.inset(high) - _shape.inset(low)) / (high - low)
	return Vector3(plan.x, minf(slope, 40.0), plan.y).normalized()


## Achsen an einem Punkt: x nach rechts, y nach oben, z nach außen.
func frame(u: float, y: float, offset: float = 0.0) -> Transform3D:
	var outward: Vector3 = normal_at(u, y)
	var right: Vector3 = Vector3.UP.cross(outward).normalized()
	return Transform3D(Basis(right, outward.cross(right), outward), point(u, y, offset))


func add_arch(station: float, radius: float, center_y: float) -> void:
	var arch: Arch = Arch.new()
	arch.u = at_station(station)
	arch.radius = radius
	arch.center_y = center_y
	arches.append(arch)


## Füllt die Fläche und spart Öffnungen aus. [param inside] erzeugt die nach innen
## gewandte Verkleidung, [param top] begrenzt die Höhe. [param tint] liefert die Farbe zu (u, y).
func fill(
	target: SurfaceBuilder, tint: Callable, offset: float = 0.0, inside: bool = false,
	top: float = INF
) -> void:
	var us: PackedFloat32Array = _columns()
	var ys: PackedFloat32Array = _rows(top)
	for column: int in us.size() - 1:
		var left: float = us[column]
		var right: float = us[column + 1]
		var middle: float = (left + right) * 0.5
		var arch: Arch = _arch_at(middle)
		for row: int in ys.size() - 1:
			var center: Vector2 = Vector2(middle, (ys[row] + ys[row + 1]) * 0.5)
			if _is_open(center):
				continue
			var low_left: float = ys[row]
			var low_right: float = ys[row]
			if arch != null and center.y < arch.center_y + arch.radius:
				# Eine Zelle reicht vom Bogen bis zu seinem Scheitel oder bis unter das Fenster.
				var is_uppermost: bool = (
					ys[row + 1] >= arch.center_y + arch.radius - _MERGE
					or _is_open(Vector2(middle, ys[row + 1] + 0.005))
				)
				low_left = minf(arch.height_at(left), ys[row + 1])
				low_right = minf(arch.height_at(right), ys[row + 1])
				if not is_uppermost or minf(low_left, low_right) >= ys[row + 1] - _MERGE:
					continue
			var corners: PackedVector2Array = [
				Vector2(left, ys[row + 1]), Vector2(right, ys[row + 1]),
				Vector2(right, low_right), Vector2(left, low_left),
			]
			_add_cell(target, corners, offset, inside, tint.call(center) as Color)


func _add_cell(
	target: SurfaceBuilder, corners: PackedVector2Array, offset: float, inside: bool, color: Color
) -> void:
	var first: int = target.vertices.size()
	for corner: Vector2 in corners:
		var normal: Vector3 = normal_at(corner.x, corner.y)
		target.add_vertex(
			point(corner.x, corner.y, offset), -normal if inside else normal,
			Vector2(station_of(corner.x), corner.y), color
		)
	if inside:
		target.add_triangle(first, first + 2, first + 1)
		target.add_triangle(first, first + 3, first + 2)
	else:
		target.add_triangle(first, first + 1, first + 2)
		target.add_triangle(first, first + 2, first + 3)


func _is_open(place: Vector2) -> bool:
	for hole: Rect2 in holes:
		if hole.has_point(place):
			return true
	return false


func _arch_at(u: float) -> Arch:
	for arch: Arch in arches:
		if absf(u - arch.u) < arch.radius:
			return arch
	return null


func _columns() -> PackedFloat32Array:
	var result: PackedFloat32Array = _steps.duplicate()
	for hole: Rect2 in holes:
		result.append(hole.position.x)
		result.append(hole.end.x)
	for arch: Arch in arches:
		for sample: int in _ARCH_SAMPLES + 1:
			result.append(arch.u - arch.radius * cos(PI * sample / _ARCH_SAMPLES))
	return _merged(result, 0.0, length)


func _rows(top: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = _shape.rows()
	for hole: Rect2 in holes:
		result.append(hole.position.y)
		result.append(hole.end.y)
	for arch: Arch in arches:
		result.append(arch.center_y + arch.radius)
	return _merged(result, BodyShape.BOTTOM, minf(top, _shape.roof))


static func _merged(values: PackedFloat32Array, low: float, high: float) -> PackedFloat32Array:
	values.sort()
	var result: PackedFloat32Array = [low]
	for value: float in values:
		if value > result[-1] + _MERGE and value < high - _MERGE:
			result.append(value)
	result.append(high)
	return result


## Schließt den Rand aller Öffnungen zwischen zwei Tiefen.
func add_reveals(target: SurfaceBuilder, from: float, to: float, color: Color) -> void:
	for hole: Rect2 in holes:
		_add_edge(target, _outline(hole, 0.0), from, to, color, true)


## Fläche auf der Außenhaut mit gerundeten Ecken; UV in Metern ab der Ecke oben links.
func patch(
	target: SurfaceBuilder, area: Rect2, radius: float, offset: float, color: Color = Color.WHITE,
	inside: bool = false
) -> void:
	var levels: PackedFloat32Array = _patch_levels(area, radius)
	var columns: int = maxi(1, ceili(area.size.x / (0.06 if face >= Face.FRONT else 0.9)))
	var first: int = target.vertices.size()
	for y: float in levels:
		var trim: float = _corner_trim(area, radius, y)
		for column: int in columns + 1:
			var u: float = lerpf(area.position.x + trim, area.end.x - trim, column / float(columns))
			var normal: Vector3 = normal_at(u, y)
			target.add_vertex(
				point(u, y, offset), -normal if inside else normal,
				Vector2(u - area.position.x, area.end.y - y), color
			)
	for row: int in levels.size() - 1:
		for column: int in columns:
			var at: int = first + row * (columns + 1) + column
			var above: int = at + columns + 1
			if inside:
				target.add_triangle(above, at + 1, above + 1)
				target.add_triangle(above, at, at + 1)
			else:
				target.add_triangle(above, above + 1, at + 1)
				target.add_triangle(above, at + 1, at)


## Flache Dose auf der Außenhaut: Deckfläche samt Rand.
func raised(
	target: SurfaceBuilder, area: Rect2, radius: float, height: float, color: Color
) -> void:
	patch(target, area, radius, height, color)
	_add_edge(target, _outline(area, radius), 0.0, height, color, false)


## Rand eines Rechtecks zwischen zwei Tiefen; [param inward] zeigt in die Öffnung.
func add_edge(
	target: SurfaceBuilder, area: Rect2, radius: float, from: float, to: float, color: Color,
	inward: bool
) -> void:
	_add_edge(target, _outline(area, radius), from, to, color, inward)


static func _corner_trim(area: Rect2, radius: float, y: float) -> float:
	var into: float = maxf(0.0, radius - minf(y - area.position.y, area.end.y - y))
	return radius - sqrt(maxf(0.0, radius * radius - into * into))


func _patch_levels(area: Rect2, radius: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = [area.position.y]
	if radius > 0.0:
		const CORNER: int = 5
		for step: int in range(1, CORNER + 1):
			result.append(area.position.y + radius * (1.0 - cos(PI * 0.5 * step / CORNER)))
		for step: int in range(CORNER, 0, -1):
			result.append(area.end.y - radius * (1.0 - cos(PI * 0.5 * step / CORNER)))
	# Der Krümmung zum Dach und zur Schürze folgen.
	for row: float in _shape.rows():
		if row > area.position.y and row < area.end.y:
			result.append(row)
	result.append(area.end.y)
	return _merged(result, area.position.y, area.end.y)


## Umriss gegen den Uhrzeigersinn, von außen gesehen.
func _outline(area: Rect2, radius: float) -> PackedVector2Array:
	var result: PackedVector2Array = []
	var levels: PackedFloat32Array = _patch_levels(area, radius)
	var span: int = maxi(1, ceili(area.size.x / (0.06 if face >= Face.FRONT else 0.9)))
	var trim: float = _corner_trim(area, radius, area.position.y)
	for step: int in span:
		result.append(Vector2(
			lerpf(area.position.x + trim, area.end.x - trim, step / float(span)), area.position.y
		))
	for y: float in levels:
		result.append(Vector2(area.end.x - _corner_trim(area, radius, y), y))
	for step: int in range(1, span):
		result.append(Vector2(
			lerpf(area.end.x - trim, area.position.x + trim, step / float(span)), area.end.y
		))
	levels.reverse()
	for y: float in levels:
		result.append(Vector2(area.position.x + _corner_trim(area, radius, y), y))
	return result


func _add_edge(
	target: SurfaceBuilder, outline: PackedVector2Array, from: float, to: float, color: Color,
	inward: bool
) -> void:
	for index: int in outline.size():
		var a: Vector2 = outline[index]
		var b: Vector2 = outline[(index + 1) % outline.size()]
		if a.distance_to(b) < _MERGE:
			continue
		var outer_a: Vector3 = point(a.x, a.y, maxf(from, to))
		var outer_b: Vector3 = point(b.x, b.y, maxf(from, to))
		var inner_a: Vector3 = point(a.x, a.y, minf(from, to))
		var inner_b: Vector3 = point(b.x, b.y, minf(from, to))
		if not inward:
			target.add_quad(outer_a, outer_b, inner_b, inner_a, Rect2(), color)
		else:
			target.add_quad(outer_b, outer_a, inner_a, inner_b, Rect2(), color)
