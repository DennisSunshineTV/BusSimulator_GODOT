class_name BodyPlan
extends RefCounted
## Aufteilung eines Wagenteils: Außenflächen mit Fenstern, Türen und Radläufen.

const _PANE_WIDTH: float = 1.55
const _PILLAR: float = 0.1
const ARCH_GAP: float = 0.1

var spec: BusSpec
var index: int
var segment: BusSpec.Segment
var shape: BodyShape
var middle: float
var left: BodyPanel
var right: BodyPanel
## Nur beim ersten bzw. letzten Wagenteil.
var front: BodyPanel
var rear: BodyPanel
## Wagenkasten zwischen den gerundeten Enden.
var side_from: float
var side_to: float


static func create(p_spec: BusSpec, p_index: int) -> BodyPlan:
	var plan: BodyPlan = BodyPlan.new()
	plan.spec = p_spec
	plan.index = p_index
	plan.segment = p_spec.segments[p_index]
	plan.shape = BodyShape.new(p_spec)
	plan.middle = plan.segment.middle()
	plan._create_panels()
	return plan


func is_first() -> bool:
	return index == 0


func is_last() -> bool:
	return index == spec.segments.size() - 1


func panels() -> Array[BodyPanel]:
	var result: Array[BodyPanel] = [left, right]
	if front != null:
		result.append(front)
	if rear != null:
		result.append(rear)
	return result


func z(station: float) -> float:
	return station - middle


func doors() -> Array[BusSpec.Door]:
	return spec.doors.filter(
		func(door: BusSpec.Door) -> bool: return spec.segment_of(door.station) == index
	)


func door_area(door: BusSpec.Door) -> Rect2:
	return Rect2(
		right.at_station(door.station) - door.width * 0.5, door.bottom, door.width,
		door.top - door.bottom
	)


func windscreen_area() -> Rect2:
	var is_coach: bool = spec.id == BusSpec.Id.COACH
	var from: float = front.at_x(1.17)
	return Rect2(
		from, 1.35 if is_coach else 0.98, front.at_x(-1.17) - from, 1.85 if is_coach else 1.76
	)


## Feld der Zielanzeige hinter der Frontscheibe.
func front_display_area() -> Rect2:
	var glass: Rect2 = windscreen_area()
	var width: float = 1.7
	var height: float = 0.24
	return Rect2(front.length * 0.5 - width * 0.5, glass.end.y - height - 0.06, width, height)


func _create_panels() -> void:
	side_from = shape.front_depth if is_first() else segment.front
	side_to = segment.back - (shape.rear_depth if is_last() else 0.0)
	left = BodyPanel.side(shape, BodyPanel.Face.LEFT, side_from, side_to, middle)
	right = BodyPanel.side(shape, BodyPanel.Face.RIGHT, side_from, side_to, middle)
	for axle: BusSpec.Axle in segment.axles:
		for panel: BodyPanel in [left, right] as Array[BodyPanel]:
			panel.add_arch(axle.station, spec.wheel_radius + ARCH_GAP, spec.wheel_radius)
	for door: BusSpec.Door in doors():
		right.holes.append(door_area(door))
	_add_windows(left, [])
	_add_windows(right, doors())
	if is_first():
		front = BodyPanel.cap(shape, BodyPanel.Face.FRONT, segment.front, middle)
		front.holes.append(windscreen_area())
	if is_last():
		rear = BodyPanel.cap(shape, BodyPanel.Face.REAR, segment.back, middle)
		var low: float = 2.25 if spec.id == BusSpec.Id.COACH else 1.55
		var from: float = rear.at_x(-0.98)
		rear.holes.append(Rect2(from, low, rear.at_x(0.98) - from, spec.window_top - low))


func _add_windows(panel: BodyPanel, blocked: Array[BusSpec.Door]) -> void:
	var from: float = side_from + (0.06 if is_first() else 0.22)
	var end: float = side_to - (0.3 if is_last() else 0.22)
	if is_first() and blocked.is_empty():
		# Fahrerfenster: tiefer als die Fahrgastfenster des Hochdeckers.
		var low: float = 1.4 if spec.id == BusSpec.Id.COACH else spec.window_bottom
		panel.holes.append(_window(panel, from, 2.0, low))
		from = 2.0 + _PILLAR
	for door: BusSpec.Door in blocked:
		_add_panes(panel, from, door.station - door.width * 0.5 - 0.07)
		from = door.station + door.width * 0.5 + 0.07
	_add_panes(panel, from, end)


func _add_panes(panel: BodyPanel, from: float, to: float) -> void:
	if to - from < 0.35:
		return
	var count: int = maxi(1, roundi((to - from) / _PANE_WIDTH))
	var width: float = (to - from + _PILLAR) / count
	for pane: int in count:
		var start: float = from + pane * width
		panel.holes.append(_window(panel, start, start + width - _PILLAR, spec.window_bottom))


func _window(panel: BodyPanel, from: float, to: float, low: float) -> Rect2:
	var u: float = minf(panel.at_station(from), panel.at_station(to))
	return Rect2(u, low, to - from, spec.window_top - low)


## Fensteröffnungen einer Fläche ohne Türen.
func windows(panel: BodyPanel) -> Array[Rect2]:
	var door_areas: Array[Rect2] = []
	if panel == right:
		for door: BusSpec.Door in doors():
			door_areas.append(door_area(door))
	return panel.holes.filter(func(hole: Rect2) -> bool: return hole not in door_areas)
