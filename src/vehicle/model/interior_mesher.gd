class_name InteriorMesher
extends RefCounted
## Fahrgastraum eines Wagenteils: Verkleidung, Boden, Decke, Haltestangen.

const _WALL_LOW: Color = Color(0.4, 0.42, 0.44)
const _WALL_HIGH: Color = Color(0.72, 0.73, 0.72)
const _FLOOR: Color = Color(0.2, 0.215, 0.235)
const _RISER: Color = Color(0.26, 0.275, 0.3)
const _RAIL: Color = Color(0.92, 0.6, 0.03)
const _DARK: Color = Color(0.13, 0.133, 0.14)
const _RAIL_X: float = 0.36
const _STAIR_FROM: float = 6.28
const _STAIR_TO: float = 7.12
const COACH_FLOOR_START: float = 2.35

var _plan: BodyPlan
var _spec: BusSpec
var _seats: SeatPlan
var _parts: PartSet
var _ceiling: float


static func build(plan: BodyPlan, seats: SeatPlan) -> PartSet:
	var mesher: InteriorMesher = InteriorMesher.new()
	mesher._plan = plan
	mesher._spec = plan.spec
	mesher._seats = seats
	mesher._parts = PartSet.new()
	mesher._ceiling = plan.shape.roof - 0.09
	mesher._build()
	return mesher._parts


func _is_coach() -> bool:
	return _spec.id == BusSpec.Id.COACH


func _build() -> void:
	_add_lining()
	_add_ceiling()
	if _is_coach():
		_add_coach_floor()
		_add_luggage_racks()
	else:
		_add_city_floor()
		_add_wheel_boxes()
		_add_rails()
		_add_door_screens()
	if _plan.is_first():
		_add_info_display()


func _add_lining() -> void:
	var sill: float = _spec.window_bottom
	var wall: Callable = func(y: float) -> Color: return _WALL_LOW if y < sill else _WALL_HIGH
	var cab: Callable = func(_y: float) -> Color: return _DARK
	for panel: BodyPanel in _plan.panels():
		panel.fill(
			_parts.on(PartSet.PLASTIC), cab if panel == _plan.front else wall, -BodyShape.LINING, true,
			_ceiling + 0.004
		)


func _from() -> float:
	return _plan.segment.front + (0.16 if _plan.is_first() else 0.0)


func _to() -> float:
	return _plan.segment.back - (0.08 if _plan.is_last() else 0.0)


func _add_ceiling() -> void:
	var top: float = _spec.window_top + 0.05
	var edge: float = BodyShape.HALF_WIDTH - _plan.shape.inset(top) - 0.03
	var profile: PackedVector2Array = [
		Vector2(edge, top), Vector2(1.02, _ceiling - 0.05), Vector2(0.88, _ceiling),
		Vector2(-0.88, _ceiling), Vector2(-1.02, _ceiling - 0.05), Vector2(-edge, top),
	]
	var from: float = _plan.z(_from())
	if _plan.is_first():
		# Hinter der geneigten, gerundeten Front beginnen.
		for point: Vector2 in profile:
			var front: BodyPanel = _plan.front
			from = maxf(from, front.point(front.at_x(point.x), point.y, -BodyShape.LINING).z)
	for panel: BodyPanel in _plan.panels():
		if panel.face >= BodyPanel.Face.FRONT:
			_add_end_plane(panel, _ceiling + 0.002, from if panel == _plan.front else _plan.z(_to()), false)
	var to: float = _plan.z(_to())
	ShapeKit.extrude(_parts.on(PartSet.PLASTIC), profile, from, to, _WALL_HIGH)
	# Lichtbänder und die dunklen Schlitze der Lüftung.
	var light_from: float = from + (2.1 if _plan.is_first() else 0.25)
	for side: float in [-1.0, 1.0] as Array[float]:
		var strip: Vector3 = Vector3(side * 0.7, _ceiling - 0.008, (light_from + to - 0.25) * 0.5)
		var half: float = (to - 0.25 - light_from) * 0.5
		_parts.on(PartSet.CEILING_LIGHT).add_box(
			strip, Basis.from_scale(Vector3(0.065, 0.012, half)), Color.WHITE
		)
		for slot: float in [0.52, 0.57] as Array[float]:
			_parts.on(PartSet.PLASTIC).add_box(
				Vector3(side * slot, _ceiling, strip.z), Basis.from_scale(Vector3(0.012, 0.004, half)),
				_DARK
			)


## Schließt Boden oder Decke bis an die gerundete Front oder das Heck.
func _add_end_plane(panel: BodyPanel, y: float, z: float, is_floor: bool) -> void:
	const STEPS: int = 20
	var target: SurfaceBuilder = _parts.on(PartSet.FLOOR if is_floor else PartSet.PLASTIC)
	var color: Color = _FLOOR if is_floor else _WALL_HIGH
	var normal: Vector3 = Vector3.UP if is_floor else Vector3.DOWN
	for step: int in STEPS:
		var a: Vector3 = panel.point(panel.length * step / STEPS, y, -0.03)
		var b: Vector3 = panel.point(panel.length * (step + 1) / STEPS, y, -0.03)
		var first: int = target.vertices.size()
		for corner: Vector3 in [a, b, Vector3(b.x, y, z), Vector3(a.x, y, z)] as Array[Vector3]:
			target.add_vertex(corner, normal, Vector2(corner.x, corner.z), color)
		if is_floor:
			target.add_triangle(first, first + 3, first + 2)
			target.add_triangle(first, first + 2, first + 1)
		else:
			target.add_triangle(first, first + 2, first + 3)
			target.add_triangle(first, first + 1, first + 2)


func _add_floor_area(x_from: float, x_to: float, from: float, to: float, y: float) -> void:
	var a: float = _plan.z(from)
	var b: float = _plan.z(to)
	_parts.on(PartSet.FLOOR).add_quad(
		Vector3(x_from, y, a), Vector3(x_to, y, a), Vector3(x_to, y, b), Vector3(x_from, y, b),
		Rect2(x_from, from, x_to - x_from, to - from), _FLOOR
	)


func _add_city_floor() -> void:
	var y: float = _spec.floor_height
	_add_floor_area(-1.22, 1.22, _plan.side_from, _plan.side_to, y)
	for panel: BodyPanel in _plan.panels():
		if panel.face >= BodyPanel.Face.FRONT:
			var end: float = _plan.side_from if panel == _plan.front else _plan.side_to
			_add_end_plane(panel, y, _plan.z(end), true)
	# Zungen unter die Drehscheibe des Gelenks.
	if not _plan.is_first():
		_add_tongue(_plan.segment.front, -1.0)
	if not _plan.is_last():
		_add_tongue(_plan.segment.back, 1.0)
	for door: BusSpec.Door in _plan.doors():
		# Gelbe Einstiegskante.
		_parts.on(PartSet.RAIL).add_box(
			Vector3(1.19, y + 0.003, _plan.z(door.station)),
			Basis.from_scale(Vector3(0.03, 0.004, door.width * 0.5)), _RAIL
		)
	for riser: SeatPlan.Riser in _seats.risers:
		if riser.section != _plan.index:
			continue
		ShapeKit.rounded_box(
			_parts.on(PartSet.FLOOR),
			Transform3D(
				Basis.IDENTITY,
				Vector3(riser.side * (riser.outer_x + 0.27) * 0.5, y + riser.height * 0.5, _plan.z((riser.from + riser.to) * 0.5))
			),
			Vector3(riser.outer_x - 0.27, riser.height, riser.to - riser.from), 0.02, _RISER
		)


func _add_tongue(station: float, direction: float) -> void:
	const REACH: float = 0.62
	var y: float = _spec.floor_height - 0.012
	var near: float = _plan.z(station)
	var far: float = near + direction * REACH
	var corners: Array[Vector3] = [
		Vector3(-1.1, y, near), Vector3(-0.8, y, far), Vector3(0.8, y, far), Vector3(1.1, y, near),
	]
	if direction > 0.0:
		corners.reverse()
	_parts.on(PartSet.FLOOR).add_quad(corners[0], corners[1], corners[2], corners[3], Rect2(), _FLOOR)


## Zum Radhaus hin offen, sonst verdeckt der Kasten von außen das Rad.
func _add_wheel_boxes() -> void:
	var top: float = _spec.wheel_radius * 2.0 + BodyPlan.ARCH_GAP + 0.03
	var inner: float = BodyMesher.wheel_well_depth() - 0.02
	for axle: BusSpec.Axle in _plan.segment.axles:
		for side: float in [-1.0, 1.0] as Array[float]:
			var width: float = 1.22 - inner
			ShapeKit.rounded_box(
				_parts.on(PartSet.PLASTIC),
				Transform3D(
					Basis.IDENTITY,
					Vector3(side * (inner + width * 0.5), (top + 0.3) * 0.5, _plan.z(axle.station))
				),
				Vector3(width, top - 0.3, (_spec.wheel_radius + BodyPlan.ARCH_GAP) * 2.0 + 0.1),
				0.05, _WALL_LOW, 3, Vector3.RIGHT * side
			)


func _pole(x: float, station: float, from: float, to: float) -> void:
	_parts.on(PartSet.RAIL).add_tube(
		Vector3(x, from, _plan.z(station)), Vector3(x, to, _plan.z(station)), 0.0165, 0.0165, 12, _RAIL
	)


func _add_rails() -> void:
	var floor_y: float = _spec.floor_height
	var height: float = floor_y + 1.92
	var from: float = _plan.segment.front + (2.35 if _plan.is_first() else 0.3)
	var to: float = _plan.segment.back - (1.0 if _plan.is_last() else 0.3)
	for side: float in [-1.0, 1.0] as Array[float]:
		var path: PackedVector3Array = [
			Vector3(side * 0.6, _ceiling, _plan.z(from)), Vector3(side * _RAIL_X, height, _plan.z(from + 0.12)),
			Vector3(side * _RAIL_X, height, _plan.z(to - 0.12)), Vector3(side * 0.6, _ceiling, _plan.z(to)),
		]
		ShapeKit.pipe(_parts.on(PartSet.RAIL), ShapeKit.rounded_path(path, 0.1), 0.016, 10, _RAIL)
		var hangers: int = floori((to - from) / 1.5)
		for hanger: int in range(1, hangers):
			var station: float = lerpf(from, to, hanger / float(hangers))
			_parts.on(PartSet.RAIL).add_tube(
				Vector3(side * _RAIL_X, height, _plan.z(station)),
				Vector3(side * (_RAIL_X + 0.02), _ceiling, _plan.z(station)), 0.012, 0.012, 8, _RAIL
			)
		_add_straps(side, from + 0.5, to - 0.5, height)
	# Stangen an jeder zweiten Sitzreihe, abwechselnd links und rechts.
	var row: int = 0
	for seat: SeatPlan.Seat in _seats.in_section(_plan.index):
		if not seat.is_aisle:
			continue
		row += 1
		if row % 2 == 0 or seat.place.z > to:
			continue
		var x: float = signf(seat.place.x) * 0.29
		_pole(x, seat.place.z + 0.16, floor_y, _ceiling)
		_add_stop_button(Vector3(x, floor_y + 1.28, _plan.z(seat.place.z + 0.16)))


func _add_straps(side: float, from: float, to: float, height: float) -> void:
	var count: int = floori((to - from) / 0.7)
	for number: int in count:
		var z: float = _plan.z(from + (number + 0.5) * (to - from) / count)
		var x: float = side * _RAIL_X
		var target: SurfaceBuilder = _parts.on(PartSet.PLASTIC)
		target.add_box(
			Vector3(x, height - 0.07, z), Basis.from_scale(Vector3(0.003, 0.085, 0.014)), _DARK
		)
		var grip: PackedVector3Array = [
			Vector3(x, height - 0.15, z), Vector3(x, height - 0.25, z - 0.06),
			Vector3(x, height - 0.25, z + 0.06),
		]
		ShapeKit.pipe(target, grip, 0.009, 6, _WALL_HIGH, true)


func _add_stop_button(place: Vector3) -> void:
	ShapeKit.rounded_box(
		_parts.on(PartSet.PLASTIC), Transform3D(Basis.IDENTITY, place), Vector3(0.055, 0.12, 0.055), 0.015,
		_RAIL
	)
	for side: float in [-1.0, 1.0] as Array[float]:
		ShapeKit.rounded_box(
			_parts.on(PartSet.BUTTON), Transform3D(Basis.IDENTITY, place + Vector3(side * 0.028, 0.02, 0.0)),
			Vector3(0.012, 0.035, 0.035), 0.005, Color.WHITE
		)


## Windschutzscheiben und Griffstangen neben den Türen.
func _add_door_screens() -> void:
	var floor_y: float = _spec.floor_height
	for door: BusSpec.Door in _plan.doors():
		for direction: float in [-1.0, 1.0] as Array[float]:
			var station: float = door.station + direction * (door.width * 0.5 + 0.075)
			if station < 1.0:
				continue
			_pole(0.56, station, floor_y, _ceiling)
			_add_stop_button(Vector3(0.56, floor_y + 1.2, _plan.z(station)))
			add_glass(
				_parts, Vector3(0.6, floor_y + 0.75, _plan.z(station)),
				Vector3(1.2, floor_y + 1.55, _plan.z(station))
			)
			_parts.on(PartSet.PLASTIC).add_box(
				Vector3(0.9, floor_y + 0.41, _plan.z(station)),
				Basis.from_scale(Vector3(0.31, 0.33, 0.012)), _WALL_LOW
			)


## Senkrechte Glasscheibe quer zum Bus.
static func add_glass(parts: PartSet, low: Vector3, high: Vector3) -> void:
	var size: Vector2 = Vector2(absf(high.x - low.x), high.y - low.y)
	parts.on(PartSet.WINDSCREEN).add_quad(
		Vector3(low.x, high.y, low.z), high, Vector3(high.x, low.y, low.z), low,
		Rect2(Vector2.ZERO, size), Color(size.x * 0.1, size.y * 0.1, 0.0)
	)


func _add_info_display() -> void:
	var station: float = COACH_FLOOR_START if _is_coach() else 2.2
	var place: Vector3 = Vector3(0.0, _ceiling - 0.13, _plan.z(station))
	ShapeKit.rounded_box(
		_parts.on(PartSet.PLASTIC), Transform3D(Basis.IDENTITY, place), Vector3(1.02, 0.2, 0.07), 0.015, _DARK
	)
	var back: Vector3 = place + Vector3(0.0, 0.0, 0.037)
	_parts.on(PartSet.DISPLAY).add_quad(
		back + Vector3(-0.47, 0.065, 0.0), back + Vector3(0.47, 0.065, 0.0),
		back + Vector3(0.47, -0.065, 0.0), back + Vector3(-0.47, -0.065, 0.0), Rect2(0, 0, 1, 1)
	)


func _add_coach_floor() -> void:
	var y: float = _spec.floor_height
	_add_floor_area(-1.22, 0.28, COACH_FLOOR_START, _to(), y)
	_add_floor_area(0.28, 1.22, COACH_FLOOR_START, _STAIR_FROM, y)
	_add_floor_area(0.28, 1.22, _STAIR_TO, _to(), y)
	_add_floor_area(-1.22, 1.22, _plan.side_from, COACH_FLOOR_START, _spec.doors[0].bottom)
	_add_end_plane(_plan.front, _spec.doors[0].bottom, _plan.z(_plan.side_from), true)
	# Vorderer Aufgang: vom Einstieg quer hinauf, dann im Gang nach hinten.
	_add_stairs(Vector2(1.21, 0.2), Vector2(0.86, 1.78), _spec.doors[0].bottom, _spec.driver_floor, true)
	_add_step_box(Vector2(-0.1, 0.45), Vector2(0.86, 1.78), _spec.driver_floor)
	_add_step_box(Vector2(-0.1, 1.2), Vector2(1.78, 2.0), _spec.driver_floor)
	_add_step_box(Vector2(-0.6, 1.2), Vector2(2.0, 2.18), 1.08)
	_add_step_box(Vector2(-0.6, 0.54), Vector2(2.18, 2.36), 1.215)
	# Neben der Stufe schließt der Boden über dem Radkasten an.
	_add_step_box(Vector2(0.54, 1.2), Vector2(2.18, 2.36), y, 1.17)
	# Mitteltreppe in den Einstiegsschacht.
	_add_stairs(Vector2(1.21, 0.28), Vector2(_STAIR_FROM, _STAIR_TO), _spec.doors[1].bottom, y, true)
	for station: float in [_STAIR_FROM, _STAIR_TO] as Array[float]:
		var inward: float = 0.012 if station == _STAIR_FROM else -0.012
		_parts.on(PartSet.PLASTIC).add_box(
			Vector3(0.76, (y + 0.3) * 0.5, _plan.z(station) - inward),
			Basis.from_scale(Vector3(0.5, (y - 0.3) * 0.5, 0.012)), _WALL_LOW
		)
		var rail: PackedVector3Array = [
			Vector3(0.3, y, _plan.z(station) - inward * 3.0), Vector3(0.3, y + 0.9, _plan.z(station) - inward * 3.0),
			Vector3(1.18, y + 0.9, _plan.z(station) - inward * 3.0),
		]
		ShapeKit.pipe(_parts.on(PartSet.RAIL), ShapeKit.rounded_path(rail, 0.12), 0.016, 10, _RAIL)


## Stufen, die von außen (x) nach innen ansteigen.
func _add_stairs(x: Vector2, stations: Vector2, low: float, high: float, has_edges: bool) -> void:
	var count: int = maxi(2, roundi((high - low) / 0.22))
	for step: int in count:
		var top: float = lerpf(low, high, (step + 1) / float(count + 1))
		var outer: float = lerpf(x.x, x.y, (step + 1) / float(count + 1))
		_add_step_box(Vector2(x.y - 0.02, outer), stations, top)
		if has_edges:
			_parts.on(PartSet.RAIL).add_box(
				Vector3(outer - 0.02, top + 0.002, _plan.z((stations.x + stations.y) * 0.5)),
				Basis.from_scale(Vector3(0.02, 0.003, (stations.y - stations.x) * 0.5 - 0.02)), _RAIL
			)


func _add_step_box(x: Vector2, stations: Vector2, top: float, base: float = 0.31) -> void:
	_parts.on(PartSet.FLOOR).add_box(
		Vector3((x.x + x.y) * 0.5, (top + base) * 0.5, _plan.z((stations.x + stations.y) * 0.5)),
		Basis.from_scale(
			Vector3(absf(x.y - x.x) * 0.5, (top - base) * 0.5, (stations.y - stations.x) * 0.5)
		), _RISER
	)


func _add_luggage_racks() -> void:
	var from: float = COACH_FLOOR_START + 0.35
	var to: float = _to() - 0.35
	var height: float = _spec.window_top + 0.03
	for side: float in [-1.0, 1.0] as Array[float]:
		var place: Vector3 = Vector3(side * 0.945, height, _plan.z((from + to) * 0.5))
		ShapeKit.rounded_box(
			_parts.on(PartSet.PLASTIC), Transform3D(Basis.IDENTITY, place), Vector3(0.49, 0.07, to - from),
			0.03, _WALL_HIGH, 3
		)
		ShapeKit.pipe(
			_parts.on(PartSet.STEEL),
			[
				Vector3(side * 0.74, height + 0.1, _plan.z(from)),
				Vector3(side * 0.74, height + 0.1, _plan.z(to)),
			], 0.012, 8, Color(0.7, 0.71, 0.72)
		)
		_parts.on(PartSet.CEILING_LIGHT).add_box(
			place + Vector3(-side * 0.18, -0.037, 0.0),
			Basis.from_scale(Vector3(0.012, 0.004, (to - from) * 0.5 - 0.05)), Color.WHITE
		)
