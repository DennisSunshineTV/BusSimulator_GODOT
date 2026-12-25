class_name JunctionArms
extends RefCounted
## Straßen, die in eine Kreuzung münden, gegen den Uhrzeigersinn sortiert.


class Arm:
	extends RefCounted
	var geometry: RoadGeometry
	## Ob die Straße mit ihrem Ende an der Kreuzung liegt, sonst mit dem Anfang.
	var at_end: bool

	func place() -> Vector3:
		return geometry.points[-1 if at_end else 0]

	## Von der Kreuzung weg, waagerecht.
	func outward() -> Vector3:
		var side: Vector3 = geometry.sides[-1 if at_end else 0]
		return Vector3(-side.z, 0.0, side.x) if at_end else Vector3(side.z, 0.0, -side.x)

	func has_centre_line() -> bool:
		return RoadLanes.has_centre_line(geometry.segment)

	## Halbe Fahrbahnbreite an der Kreuzung.
	func half() -> float:
		return geometry.halves[-1 if at_end else 0]


var arms: Array[Arm] = []


static func collect(junctions: Array[RoadJunction], roads: Array[RoadGeometry]) -> Dictionary[RoadJunction, JunctionArms]:
	const SAME: float = 0.1
	const SAME_LEVEL: float = 2.0
	var ends: Dictionary[Vector2i, Array] = {}
	for geometry: RoadGeometry in roads:
		if not geometry.segment.is_drivable():
			continue
		for at_end: bool in [false, true] as Array[bool]:
			var arm: Arm = Arm.new()
			arm.geometry = geometry
			arm.at_end = at_end
			var cell: Vector2i = _cell_of(geometry.segment.points[-1 if at_end else 0])
			if not ends.has(cell):
				ends[cell] = []
			ends[cell].append(arm)
	var result: Dictionary[RoadJunction, JunctionArms] = {}
	for junction: RoadJunction in junctions:
		var meeting: JunctionArms = JunctionArms.new()
		var home: Vector2i = _cell_of(junction.center)
		for x: int in range(-1, 2):
			for y: int in range(-1, 2):
				for arm: Arm in ends.get(home + Vector2i(x, y), []) as Array:
					var line: PackedVector3Array = arm.geometry.segment.points
					var gap: Vector3 = line[-1 if arm.at_end else 0] - junction.center
					if Vector2(gap.x, gap.z).length() < SAME and absf(gap.y) < SAME_LEVEL:
						meeting.arms.append(arm)
		meeting.arms.sort_custom(func(a: Arm, b: Arm) -> bool: return _angle_of(a) < _angle_of(b))
		result[junction] = meeting
	return result


static func _cell_of(place: Vector3) -> Vector2i:
	return Vector2i(floori(place.x / 8.0), floori(place.z / 8.0))


static func _angle_of(arm: Arm) -> float:
	var outward: Vector3 = arm.outward()
	return atan2(-outward.z, outward.x)


## Querrichtung der Straße, an deren Rand eine Bordsteinkurve anschließt, sonst [param usual].
func across_at(edge: Vector3, usual: Vector3) -> Vector3:
	const SAME: float = 0.1
	for arm: Arm in arms:
		var side: Vector3 = arm.geometry.sides[-1 if arm.at_end else 0]
		for direction: Vector3 in [side, -side] as Array[Vector3]:
			var border: Vector3 = arm.place() + direction * arm.half()
			if border.distance_to(edge) < SAME and direction.dot(usual) > 0.3:
				return direction
	return usual


## Breiteste Straße der höchsten Klasse; [code]null[/code], wenn keine einmündet.
func main() -> RoadGeometry:
	var best: RoadGeometry = null
	for arm: Arm in arms:
		var segment: RoadSegment = arm.geometry.segment
		if best == null or segment.rank() < best.segment.rank():
			best = arm.geometry
		elif segment.rank() == best.segment.rank() and segment.width > best.segment.width:
			best = arm.geometry
	return best


## Ob sich hier nur Autobahnen und ihre Rampen treffen.
func is_on_motorway() -> bool:
	for arm: Arm in arms:
		if arm.geometry.segment.road_class > WorldTypes.RoadClass.LINK:
			return false
	return not arms.is_empty()


## Nummern der beiden Arme, zwischen denen die Hauptstraße hindurchführt; leer, wo sich
## gleichrangige Straßen kreuzen.
func through() -> PackedInt32Array:
	var best: float = INF
	for arm: Arm in arms:
		if arm.has_centre_line():
			best = minf(best, arm.geometry.segment.rank())
	var found: PackedInt32Array = []
	for number: int in arms.size():
		if arms[number].has_centre_line() and arms[number].geometry.segment.rank() == best:
			found.append(number)
	return found if found.size() == 2 else PackedInt32Array()
