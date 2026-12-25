class_name ThroughMesher
extends RefCounted
## Führt Decke und Markierung einer Hauptstraße als Band über die Kreuzung hinweg, an Gabelungen
## von Rampen nur deren Randlinien.
##
## Das Band liegt dicht über der Kreuzungsfläche und wird nur gezeichnet, nicht befahren.

const _STEP: float = 1.0
const _LIFT: float = 0.006
## Neben dem Band bleibt die Rinne am Bordstein frei.
const _GUTTER: float = 0.32
## Punkte quer über das Band, damit es sich der Fläche darunter anschmiegt.
const _ACROSS: int = 4


static func add(target: SurfaceBuilder, origin: Vector3, junction: RoadJunction, meeting: JunctionArms) -> void:
	var pair: PackedInt32Array = meeting.through()
	if pair.is_empty():
		return
	var from: JunctionArms.Arm = meeting.arms[pair[0]]
	var to: JunctionArms.Arm = meeting.arms[pair[1]]
	var start: Vector3 = from.place()
	var end: Vector3 = to.place()
	var reach: float = start.distance_to(end) / 3.0
	var first_control: Vector3 = start - from.outward() * reach
	var last_control: Vector3 = end - to.outward() * reach
	var rows: int = maxi(2, ceili(start.distance_to(end) / _STEP))
	# Beim Gehen von "from" nach "to" liegt rechts die Ecke hinter "from".
	var count: int = meeting.arms.size()
	var is_open: Array[bool] = [(pair[1] + 1) % count != pair[0], (pair[0] + 1) % count != pair[1]]
	var is_rural: bool = _is_rural(from) and _is_rural(to)
	var turn: float = 1.0 if from.at_end else -1.0
	if turn < 0.0:
		is_open.reverse()
	var look: Color = Color(
		float(not is_open[0]), float(not is_open[1]),
		from.geometry.character.age, from.geometry.character.variation
	)
	# Neben Abbiegestreifen und Sperrflächen endet die Mittellinie vor der Kreuzung.
	var is_split: bool = _spread(from) + _spread(to) > 0.05
	var style: float = RoadMarkings.code(
		RoadMarkings.Style.THROUGH_RURAL if is_rural else RoadMarkings.Style.THROUGH_TOWN,
		RoadLanes.Middle.OPEN if is_split else RoadLanes.Middle.CLOSED
	)
	var travelled: float = 0.0
	var before: Vector3 = start
	var first: int = target.vertices.size()
	for row: int in rows + 1:
		var share: float = row / float(rows)
		var middle: Vector3 = start.bezier_interpolate(first_control, last_control, end, share)
		var ahead: Vector3 = start.bezier_derivative(first_control, last_control, end, share)
		var side: Vector3 = Vector3(-ahead.z, 0.0, ahead.x).normalized()
		travelled += before.distance_to(middle)
		before = middle
		var half: float = lerpf(from.half(), to.half(), share)
		var spread: float = lerpf(_spread(from), _spread(to), share)
		var along: float = (from.geometry.length() if from.at_end else 0.0) + travelled * turn
		for step: int in _ACROSS + 1:
			var lateral: float = (half if is_rural else half - _GUTTER) * (step * 2.0 / _ACROSS - 1.0)
			var place: Vector3 = middle + side * lateral
			place.y = junction.height_at(Vector2(place.x, place.z), middle.y) + _LIFT
			target.add_vertex(place - origin, Vector3.UP, Vector2(lateral * turn, along), look)
			target.add_custom(Vector4(half, style, float(is_open[0]), float(is_open[1])))
			target.add_second_uv(Vector2(-spread, spread))
	for row: int in rows:
		for step: int in _ACROSS:
			var near: int = first + row * (_ACROSS + 1) + step
			var far: int = near + _ACROSS + 1
			target.add_triangle(far, far + 1, near + 1)
			target.add_triangle(far, near + 1, near)


## Randlinie einer Rampe entlang einer Ecke, an der sie sich gabelt oder mit einer anderen vereint.
static func add_ramp_edge(
	target: SurfaceBuilder, origin: Vector3, junction: RoadJunction, edge: RoadEdge
) -> void:
	const HALF: float = 2.0
	# Der Shader malt die Linie 0,3 m neben den Rand; das Band reicht beiderseits etwas weiter.
	const INSETS: Array[float] = [0.45, 0.15]
	var look: Color = Color(0.0, 0.0, edge.character.age, edge.character.variation)
	var first: int = target.vertices.size()
	for index: int in edge.line.size():
		for inset: float in INSETS:
			var place: Vector3 = edge.at(index, -inset, 0.0)
			place.y = junction.height_at(Vector2(place.x, place.z), place.y) + _LIFT
			target.add_vertex(place - origin, Vector3.UP, Vector2(HALF - inset, edge.along[index]), look)
			target.add_custom(Vector4(
				HALF, RoadMarkings.Style.RAMP_EDGE, RoadMesher.NO_YIELD, RoadMesher.NO_YIELD
			))
			target.add_second_uv(Vector2.ZERO)
	for index: int in edge.line.size() - 1:
		var near: int = first + index * 2
		target.add_triangle(near + 2, near + 3, near + 1)
		target.add_triangle(near + 2, near + 1, near)


## Abstand der inneren Linien von der Achse.
static func _spread(arm: JunctionArms.Arm) -> float:
	return RoadLanes.inner_lines(arm.geometry.segment, arm.half()).y


static func _is_rural(arm: JunctionArms.Arm) -> bool:
	return RoadMarkings.style_of(arm.geometry.segment) == RoadMarkings.Style.RURAL
