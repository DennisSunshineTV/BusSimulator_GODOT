class_name RoomLayout
extends RefCounted
## Verteilt Möbel im Grundriss, ohne dass sich etwas überschneidet oder die Tür verstellt.

const _BEHIND: float = 0.03

var plan: InteriorPlan
var extent: Rect2

var _taken: Array[PackedVector2Array] = []


func _init(p_plan: InteriorPlan) -> void:
	plan = p_plan
	extent = plan.extent()
	var half: float = plan.door.width() * 0.5 + 0.25
	keep_free(Rect2(-half, -1.0, half * 2.0, 3.4))


func keep_free(area: Rect2) -> void:
	_taken.append(PackedVector2Array([
		area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)
	]))


## Lage eines Möbels: [param center] im Grundriss, Vorderseite nach [param facing].
static func at(center: Vector2, facing: Vector2) -> Transform3D:
	var front: Vector3 = Vector3(facing.x, 0.0, -facing.y).normalized()
	return Transform3D(Basis(Vector3.UP.cross(front), Vector3.UP, front), Vector3(center.x, 0.0, -center.y))


static func _corners(center: Vector2, size: Vector2, facing: Vector2, margin: float) -> PackedVector2Array:
	var front: Vector2 = facing.normalized() * (size.y * 0.5 + margin)
	var side: Vector2 = Vector2(-facing.y, facing.x).normalized() * (size.x * 0.5 + margin)
	return [center - side - front, center + side - front, center + side + front, center - side + front]


## Ob ein Rechteck ganz im Raum liegt, gleich was dort steht.
func is_inside(center: Vector2, size: Vector2, facing: Vector2) -> bool:
	return Geometry2D.clip_polygons(_corners(center, size, facing, 0.0), plan.room).is_empty()


## Ob ein Möbel der Breite und Tiefe [param size] hier Platz hat; [param gap] bleibt ringsum frei.
func fits(center: Vector2, size: Vector2, facing: Vector2, gap: float = 0.0) -> bool:
	if not is_inside(center, size, facing):
		return false
	var wide: PackedVector2Array = _corners(center, size, facing, gap - 0.005)
	return _taken.all(func(other: PackedVector2Array) -> bool:
		return Geometry2D.intersect_polygons(wide, other).is_empty())


func claim(center: Vector2, size: Vector2, facing: Vector2) -> void:
	_taken.append(_corners(center, size, facing, 0.0))


## Sucht den Platz auf und belegt ihn; [code]null[/code]-Ersatz ist [method is_nowhere].
func put(center: Vector2, size: Vector2, facing: Vector2, gap: float = 0.0) -> Transform3D:
	if not fits(center, size, facing, gap):
		return Transform3D(Basis(), Vector3.INF)
	claim(center, size, facing)
	return at(center, facing)


static func is_nowhere(place: Transform3D) -> bool:
	return place.origin == Vector3.INF


## Reihe gleicher Möbel an den Wänden. Möbel der Höhe [param height] verdecken kein Fenster; 0 lässt
## Fenster außer Acht. [param most] begrenzt die Zahl,
## [param edges] schränkt auf einzelne Wände ein.
func along_walls(
	size: Vector2, height: float, most: int = 1000, edges: PackedInt32Array = []
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var order: PackedInt32Array = edges if not edges.is_empty() else walls_from_back()
	for edge: int in order:
		var a: Vector2 = plan.wall_from(edge)
		var b: Vector2 = plan.wall_to(edge)
		var length: float = a.distance_to(b)
		var along: Vector2 = (b - a) / maxf(length, 0.001)
		var facing: Vector2 = plan.inward(edge)
		var run: float = 0.04
		while run + size.x <= length - 0.03 and result.size() < most:
			var center: Vector2 = a + along * (run + size.x * 0.5) + facing * (size.y * 0.5 + _BEHIND)
			if not _is_at_window(edge, run, run + size.x, height) and fits(center, size, facing):
				claim(center, size, facing)
				result.append(at(center, facing))
				run += size.x
			else:
				run += 0.15
	return result


## Ein Möbel an der Wand [param edge], so nah wie möglich gegenüber der Tür.
func at_wall(size: Vector2, edge: int) -> Transform3D:
	const STEP: float = 0.15
	var a: Vector2 = plan.wall_from(edge)
	var b: Vector2 = plan.wall_to(edge)
	var along: Vector2 = (b - a).normalized()
	var facing: Vector2 = plan.inward(edge)
	var room: float = a.distance_to(b) - size.x - 0.06
	var wished: float = clampf((Vector2.ZERO - a).dot(along) - size.x * 0.5, 0.03, maxf(room, 0.03))
	for step: int in ceili(maxf(room, 0.0) / STEP) * 2 + 1:
		var shift: float = ceilf(step * 0.5) * STEP * (1.0 if step % 2 == 0 else -1.0)
		var run: float = wished + shift
		if run < 0.02 or run > room + 0.04:
			continue
		var center: Vector2 = a + along * (run + size.x * 0.5) + facing * (size.y * 0.5 + _BEHIND)
		if fits(center, size, facing):
			claim(center, size, facing)
			return at(center, facing)
	return Transform3D(Basis(), Vector3.INF)


## Dasselbe an der Rückwand, notfalls an einer anderen; Liste mit einem oder keinem Platz.
func opposite_door(size: Vector2) -> Array[Transform3D]:
	var order: PackedInt32Array = [back_wall()]
	order.append_array(walls_from_back())
	for edge: int in order:
		var place: Transform3D = at_wall(size, edge)
		if not is_nowhere(place):
			return [place]
	return []


## Wände von hinten nach vorn.
func walls_from_back() -> PackedInt32Array:
	var order: Array[int] = []
	order.assign(range(plan.room.size()))
	order.sort_custom(func(a: int, b: int) -> bool:
		return (plan.wall_from(a) + plan.wall_to(a)).y > (plan.wall_from(b) + plan.wall_to(b)).y)
	return PackedInt32Array(order)


## Längste Wand gegenüber der Tür.
func back_wall() -> int:
	var result: int = 0
	var best: float = -INF
	for edge: int in plan.room.size():
		var length: float = plan.wall_from(edge).distance_to(plan.wall_to(edge))
		var score: float = -plan.inward(edge).y * minf(length, 8.0) * 2.0 + (
			plan.wall_from(edge) + plan.wall_to(edge)
		).y * 0.2
		if score > best:
			best = score
			result = edge
	return result


func _is_at_window(edge: int, from: float, to: float, height: float) -> bool:
	var a: Vector2 = plan.wall_from(edge)
	var along: Vector2 = (plan.wall_to(edge) - a).normalized()
	for gap: InteriorPlan.Gap in plan.gaps:
		if gap.edge != edge or gap.low >= height:
			continue
		var one: float = (gap.from - a).dot(along)
		var two: float = (gap.to - a).dot(along)
		if maxf(one, two) > from and minf(one, two) < to:
			return true
	return false


## Raster freier Plätze in der Fläche, von vorn nach hinten.
func grid(
	size: Vector2, pitch: Vector2, facing: Vector2, area: Rect2, gap: float = 0.0, most: int = 1000
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var columns: int = maxi(1, floori(area.size.x / pitch.x))
	var rows: int = maxi(1, floori(area.size.y / pitch.y))
	var start: Vector2 = area.get_center() - Vector2(columns - 1, rows - 1) * pitch * 0.5
	for row: int in rows:
		for column: int in columns:
			var place: Transform3D = put(start + Vector2(column, row) * pitch, size, facing, gap)
			if not is_nowhere(place) and result.size() < most:
				result.append(place)
	return result
