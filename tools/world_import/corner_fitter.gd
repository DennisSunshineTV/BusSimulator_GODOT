class_name CornerFitter
extends RefCounted
## Rundet die Ecke zwischen zwei Straßen aus.

const _MAX_TANGENT: float = 12.0
const _MAX_TRIM: float = 32.0
## Bordsteinradien, wo eine Buslinie abbiegen kann: der größte, für den vor den Häusern Platz ist.
const _BUS_RADII: Array[float] = [12.0, 10.0, 8.0]
const _MAX_BUS_TANGENT: float = 16.0
## Winkel zwischen zwei Punkten einer Rundung.
const _ARC_STEP: float = deg_to_rad(11.0)
const FILLET_STEPS: int = 6
const _STRAIGHT_STEP: float = 2.5
## Fast gestreckte Winkel bilden keine Ecke.
const _STRAIGHT_ANGLE: float = deg_to_rad(165.0)


## Kürzt beide Arme bis hinter die Ausrundung zwischen linker Kante von
## [param arm] und rechter Kante von [param next]; liefert die Tangentenlänge. [param is_free] sagt,
## ob an einer Stelle neben der Kreuzungsmitte Platz für den Bordstein ist.
static func fit(arm: JunctionArm, next: JunctionArm, is_free: Callable) -> float:
	var angle: float = _angle_between(arm, next)
	if _is_outside(angle):
		# Außenseite eines Knicks: Sie wird ausgerundet, ohne die Arme weiter zu kürzen.
		return _MAX_TANGENT
	if angle > _STRAIGHT_ANGLE:
		return 0.0
	var from: Vector2 = JunctionArm.left_of(arm.direction) * arm.half_width
	var to: Vector2 = -JunctionArm.left_of(next.direction) * next.half_width
	var hit: Variant = Geometry2D.line_intersects_line(from, arm.direction, to, next.direction)
	if hit == null:
		return 0.0
	var corner: Vector2 = hit
	var radius: float = minf(_corner_radius(arm.segment), _corner_radius(next.segment))
	var longest: float = _MAX_TANGENT
	if arm.segment.has_meta(&"bus") and next.segment.has_meta(&"bus"):
		var bisector: Vector2 = (arm.direction + next.direction).normalized()
		for wide: float in _BUS_RADII:
			longest = _MAX_BUS_TANGENT if wide > _BUS_RADII[-1] else _MAX_TANGENT
			var used: float = minf(wide, longest * tan(angle * 0.5))
			radius = maxf(radius, wide)
			if is_free.call(corner + bisector * used * (1.0 / sin(angle * 0.5) - 1.0)):
				break
			radius = minf(radius, _BUS_RADII[-1])
	var tangent: float = minf(radius / tan(angle * 0.5), longest)
	var own: float = maxf(tangent, _length_for_walks(arm.sidewalk_left, next.sidewalk_right, angle))
	var other: float = maxf(tangent, _length_for_walks(next.sidewalk_right, arm.sidewalk_left, angle))
	arm.trim = clampf((corner - from).dot(arm.direction) + own, arm.trim, _MAX_TRIM)
	next.trim = clampf((corner - to).dot(next.direction) + other, next.trim, _MAX_TRIM)
	return tangent


static func _angle_between(arm: JunctionArm, next: JunctionArm) -> float:
	return fposmod(
		atan2(-next.direction.y, next.direction.x) - atan2(-arm.direction.y, arm.direction.x), TAU
	)


static func _is_outside(angle: float) -> bool:
	return angle > TAU - _STRAIGHT_ANGLE


## Strecke ab dem Schnittpunkt der Fahrbahnränder, ab der in einer spitzen Ecke beide Gehwege
## nebeneinander Platz haben.
static func _length_for_walks(own: float, other: float, angle: float) -> float:
	const MARGIN: float = 0.4
	if own + other <= 0.0 or angle > PI * 0.5:
		return 0.0
	return (other + own * cos(angle)) / sin(angle) + MARGIN


static func _corner_radius(segment: RoadSegment) -> float:
	match segment.road_class:
		WorldTypes.RoadClass.LINK, WorldTypes.RoadClass.MAIN, WorldTypes.RoadClass.MINOR:
			return 8.0 if segment.in_town else 12.0
		WorldTypes.RoadClass.LOCAL:
			return 5.0
	return 2.5


static func _rounding(arm: JunctionArm, next: JunctionArm, tangent: float) -> PackedVector2Array:
	var from: Vector2 = Vector2(arm.edge_left.x, arm.edge_left.z)
	var to: Vector2 = Vector2(next.edge_right.x, next.edge_right.z)
	var hit: Variant = Geometry2D.line_intersects_line(from, arm.outward, to, next.outward)
	var reach: float = -1.0
	if hit != null:
		var control: Vector2 = hit
		reach = minf((from - control).dot(arm.outward), (to - control).dot(next.outward))
		var is_near: bool = reach < maxf(arm.trim, next.trim) + arm.half_width + next.half_width
		if reach >= 0.0 and (is_near or not _is_outside(_angle_between(arm, next))):
			return _arc(control, arm.outward, next.outward, minf(reach, tangent))
	if not _is_outside(_angle_between(arm, next)):
		return []
	# Spitzkehre: Der äußere Rand läuft hinter dem Knoten herum.
	const STEPS: int = 14
	var bulge: float = (arm.half_width + next.half_width) * 0.66
	var a: Vector2 = from - arm.outward * arm.trim
	var b: Vector2 = to - next.outward * next.trim
	var points: PackedVector2Array = []
	for step: int in STEPS + 1:
		points.append(a.bezier_interpolate(
			a - arm.outward * bulge, b - next.outward * bulge, b, step / float(STEPS)
		))
	return points


## Übergang ohne Ecke: Er verlässt die eine Kante in ihrer Richtung und kommt in der der anderen an,
## etwa wo eine Haltebucht in die Straße mündet. Die Zwischenpunkte lassen den Rand der Steigung
## der durchgehenden Straße folgen.
static func _run_over(from: Vector2, to: Vector2, arm: JunctionArm, next: JunctionArm) -> PackedVector2Array:
	const LEAST_AHEAD: float = 0.5
	var points: PackedVector2Array = []
	var length: float = from.distance_to(to)
	var parts: int = ceili(length / _STRAIGHT_STEP)
	var along: Vector2 = from.direction_to(to)
	var is_smooth: bool = along.dot(-arm.outward) > LEAST_AHEAD and along.dot(next.outward) > LEAST_AHEAD
	for part: int in range(1, parts):
		var share: float = part / float(parts)
		if is_smooth:
			points.append(from.bezier_interpolate(
				from - arm.outward * length / 3.0, to - next.outward * length / 3.0, to, share
			))
		else:
			points.append(from.lerp(to, share))
	return points


## Kreisbogen, der beide Schenkel [param reach] Meter neben ihrem Schnittpunkt berührt.
static func _arc(corner: Vector2, along: Vector2, next_along: Vector2, reach: float) -> PackedVector2Array:
	const LEAST_STEPS: int = 3
	var half: float = absf(along.angle_to(next_along)) * 0.5
	var middle: Vector2 = corner + (along + next_along).normalized() * reach / cos(half)
	var start: Vector2 = corner + along * reach - middle
	var sweep: float = start.angle_to(corner + next_along * reach - middle)
	var steps: int = maxi(LEAST_STEPS, ceili(absf(sweep) / _ARC_STEP))
	var points: PackedVector2Array = []
	for step: int in steps + 1:
		points.append(middle + start.rotated(sweep * step / float(steps)))
	return points


## Übergang vom Fahrbahnrand bei [param edge] in einen Kreis um den Ursprung, den er in
## [param on_circle] erreicht.
static func fillet(edge: Vector2, along: Vector2, on_circle: Vector2) -> PackedVector2Array:
	var hit: Variant = Geometry2D.line_intersects_line(edge, along, on_circle, on_circle.orthogonal())
	var control: Vector2 = hit if hit != null else (edge + on_circle) * 0.5
	if (edge - control).dot(along) < 0.0 or control.distance_to(on_circle) > edge.distance_to(on_circle):
		control = (edge + on_circle) * 0.5
	var points: PackedVector2Array = []
	for step: int in FILLET_STEPS + 1:
		var share: float = step / float(FILLET_STEPS)
		points.append(edge.lerp(control, share).lerp(control.lerp(on_circle, share), share))
	return points


## Bordsteinkurve von der linken Kante von [param arm] zur rechten von [param next]. Ihre Höhen
## steigen gleichmäßig; genauer legt sie [JunctionShaper] fest.
static func curve(arm: JunctionArm, next: JunctionArm, tangent: float) -> PackedVector3Array:
	const SHORTEST: float = 0.02
	var from: Vector2 = Vector2(arm.edge_left.x, arm.edge_left.z)
	var to: Vector2 = Vector2(next.edge_right.x, next.edge_right.z)
	var flat: PackedVector2Array = [from]
	if tangent > 0.0:
		flat.append_array(_rounding(arm, next, tangent))
	if flat.size() < 2:
		flat.append_array(_run_over(from, to, arm, next))
	flat.append(to)
	drop_reversals(flat)

	var total: float = 0.0
	for index: int in range(1, flat.size()):
		total += flat[index - 1].distance_to(flat[index])
	var line: PackedVector3Array = []
	var travelled: float = 0.0
	for index: int in flat.size():
		if index > 0:
			var part: float = flat[index - 1].distance_to(flat[index])
			travelled += part
			if part < SHORTEST:
				if index < flat.size() - 1:
					continue
				# Der Endpunkt bleibt, sein Doppelgänger davor nicht.
				if line.size() > 1:
					line.remove_at(line.size() - 1)
		var height: float = lerpf(
			arm.edge_left.y, next.edge_right.y, travelled / maxf(total, 0.001)
		)
		line.append(Vector3(flat[index].x, height, flat[index].y))
	return line


## In engen Ecken beginnt die Rundung manchmal ein Stück hinter der Kante; die Kurve liefe dort
## kurz zurück.
static func drop_reversals(line: PackedVector2Array) -> void:
	var index: int = 1
	while index < line.size() - 1:
		var before: Vector2 = line[index] - line[index - 1]
		var after: Vector2 = line[index + 1] - line[index]
		if before.dot(after) < 0.0:
			line.remove_at(index)
			index = maxi(index - 1, 1)
		else:
			index += 1


## Gehwege an einer Ecke. Liegt in einer spitzen Ecke gleich die nächste Kreuzung, passt dort keiner
## hin: Er zeigte auf die andere Fahrbahn.
static func walks_around(corner: PackedVector3Array, arm: JunctionArm, next: JunctionArm) -> Vector2:
	const OPPOSITE: float = -0.7
	var directions: PackedVector3Array = RoadEdge.corner_directions(corner)
	var first: Vector2 = Vector2(directions[0].x, directions[0].z).normalized()
	var last: Vector2 = Vector2(directions[-1].x, directions[-1].z).normalized()
	if (
		first.dot(JunctionArm.left_of(arm.outward)) < OPPOSITE
		or last.dot(-JunctionArm.left_of(next.outward)) < OPPOSITE
	):
		return Vector2.ZERO
	return Vector2(arm.sidewalk_left, next.sidewalk_right)
