class_name RoofGables
extends RefCounted
## Wandflächen zwischen Traufe und Dach für [RoofPlan].


## Wandflächen zwischen Traufhöhe und der Dachunterseite [param height].
static func above(
	plan: RoofPlan, outline: PackedVector2Array, height: Callable, center: Vector2, across: Vector2
) -> void:
	for index: int in outline.size():
		var a: Vector2 = outline[index]
		var b: Vector2 = outline[(index + 1) % outline.size()]
		var stops: PackedVector2Array = [a, b]
		var side_a: float = (a - center).dot(across)
		var side_b: float = (b - center).dot(across)
		if side_a * side_b < -0.0001:
			stops.insert(1, a.lerp(b, side_a / (side_a - side_b)))
		var top: PackedVector3Array = []
		var highest: float = 0.0
		for stop: Vector2 in stops:
			var level: float = height.call(stop)
			highest = maxf(highest, level)
			top.append(Vector3(stop.x, maxf(level, 0.0), stop.y))
		if highest > 0.03:
			plan.gables.append(top)


## Wie [method above] für Wände, über denen mehrere Flügel zusammentreffen.
static func over_walls(plan: RoofPlan) -> void:
	const STEP: float = 0.6
	for index: int in plan.ring.size():
		var a: Vector2 = plan.ring[index]
		var b: Vector2 = plan.ring[(index + 1) % plan.ring.size()]
		var steps: int = maxi(1, ceili(a.distance_to(b) / STEP))
		var stops: PackedFloat32Array = []
		for step: int in steps + 1:
			stops.append(step / float(steps))
		for wing: RoofWing in plan.wings:
			var side_a: float = (a - wing.center).dot(wing.across())
			var side_b: float = (b - wing.center).dot(wing.across())
			if side_a * side_b < -0.0001:
				stops.append(side_a / (side_a - side_b))
		stops.sort()
		var top: PackedVector3Array = []
		var highest: float = 0.0
		for share: float in stops:
			var place: Vector2 = a.lerp(b, share)
			var level: float = _height_over(plan, place)
			highest = maxf(highest, level)
			# Punkte auf einer Geraden sind überflüssig; ein Giebel behält so genau drei.
			var stop: Vector3 = Vector3(place.x, level, place.y)
			while top.size() > 1 and _is_between(top[-2], top[-1], stop):
				top.remove_at(top.size() - 1)
			top.append(stop)
		if highest > 0.03:
			plan.gables.append(top)


static func _is_between(a: Vector3, middle: Vector3, b: Vector3) -> bool:
	var share: float = a.distance_to(middle) / maxf(a.distance_to(b), 0.001)
	return a.lerp(b, minf(share, 1.0)).distance_to(middle) < 0.015


static func _height_over(plan: RoofPlan, place: Vector2) -> float:
	const MARGIN: float = 0.6
	var height: float = 0.0
	for wing: RoofWing in plan.wings:
		if wing.contains(place, MARGIN):
			height = maxf(height, wing.height_at(place))
	return height


## Giebel über dem Inneren des Baus, wo keine Außenwand bis unter das Dach reicht.
static func inside(plan: RoofPlan, wing: RoofWing) -> void:
	const BESIDE_WALL: float = 0.6
	if wing.has_hips():
		return
	for end: float in [-1.0, 1.0] as Array[float]:
		var middle: Vector2 = wing.point(wing.half_length * end, 0.0)
		var is_inside: bool = wing.start_inside if end < 0.0 else wing.end_inside
		if is_inside or not Geometry2D.is_point_in_polygon(middle, plan.ring):
			continue
		var has_wall: bool = false
		for index: int in plan.ring.size():
			var a: Vector2 = plan.ring[index - 1]
			var b: Vector2 = plan.ring[index]
			var distance: float = Geometry2D.get_closest_point_to_segment(middle, a, b).distance_to(middle)
			var is_parallel: bool = absf(a.direction_to(b).dot(wing.across())) > 0.97
			has_wall = has_wall or is_parallel and distance < BESIDE_WALL
		if not has_wall:
			var left: Vector2 = wing.point(wing.half_length * end, -wing.half_width * end)
			var right: Vector2 = wing.point(wing.half_length * end, wing.half_width * end)
			plan.gables.append(PackedVector3Array([
				Vector3(right.x, 0.0, right.y), Vector3(middle.x, wing.rise, middle.y),
				Vector3(left.x, 0.0, left.y)
			]))
