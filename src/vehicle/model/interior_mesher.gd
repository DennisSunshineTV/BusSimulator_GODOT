class_name InteriorMesher
extends RefCounted
## Fahrgastraum eines Wagenteils: Verkleidung, Boden, Decke, Haltestangen.

const WALL_LOW: Color = Color(0.4, 0.42, 0.44)
const WALL_HIGH: Color = Color(0.72, 0.73, 0.72)
const FLOOR: Color = Color(0.2, 0.215, 0.235)
const RISER: Color = Color(0.26, 0.275, 0.3)
const RAIL: Color = Color(0.92, 0.6, 0.03)
const DARK: Color = Color(0.13, 0.133, 0.14)
## Haltestangen unter der Decke und ihre Schlaufen.
const RAIL_X: float = 0.36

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
		CoachInterior.build(_plan, _parts, _to())
	else:
		_add_city_floor()
		_add_wheel_boxes()
		_add_rails()
		_add_door_screens()
		InteriorFittings.build(_plan, _parts, _ceiling)
	_add_passenger_screen()


func _add_lining() -> void:
	var sill: float = _spec.window_bottom
	for panel: BodyPanel in _plan.panels():
		# Rund um den Fahrer ist die Verkleidung dunkel, sonst spiegelt sie sich in der Scheibe.
		var cab_end: float = 2.04 if panel == _plan.left else _spec.doors[0].station
		var wall: Callable = func(spot: Vector2) -> Color:
			if panel == _plan.front or (_plan.is_first() and panel != _plan.rear and panel.station_of(spot.x) < cab_end):
				return DARK
			return WALL_LOW if spot.y < sill else WALL_HIGH
		panel.fill(_parts.on(PartSet.PLASTIC), wall, -BodyShape.LINING, true, _ceiling + 0.004)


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
	var to: float = _plan.z(_to())
	# Innerhalb der gerundeten Enden bleiben, sonst ragt die Decke durch die Dachkante.
	for point: Vector2 in profile:
		if _plan.is_first():
			from = maxf(from, _end_lining(_plan.front, point))
		if _plan.is_last():
			to = minf(to, _end_lining(_plan.rear, point))
	for panel: BodyPanel in _plan.panels():
		if panel.face >= BodyPanel.Face.FRONT:
			add_end_plane(_parts, panel, _ceiling + 0.002, from if panel == _plan.front else to, false)
	ShapeKit.extrude(_parts.on(PartSet.PLASTIC), profile, from, to, WALL_HIGH)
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
				DARK
			)


## Lage der Innenhaut von Front oder Heck an einem Punkt des Querschnitts.
func _end_lining(panel: BodyPanel, spot: Vector2) -> float:
	return panel.point(panel.at_x(spot.x), spot.y, -BodyShape.LINING).z


## Schließt Boden oder Decke bis an die gerundete Front oder das Heck.
static func add_end_plane(parts: PartSet, panel: BodyPanel, y: float, z: float, is_floor: bool) -> void:
	const STEPS: int = 20
	var target: SurfaceBuilder = parts.on(PartSet.FLOOR if is_floor else PartSet.PLASTIC)
	var color: Color = FLOOR if is_floor else WALL_HIGH
	var normal: Vector3 = Vector3.UP if is_floor else Vector3.DOWN
	for step: int in STEPS:
		var a: Vector3 = panel.point(panel.length * step / STEPS, y, -BodyShape.LINING * 0.8)
		var b: Vector3 = panel.point(panel.length * (step + 1) / STEPS, y, -BodyShape.LINING * 0.8)
		var first: int = target.vertices.size()
		for corner: Vector3 in [a, b, Vector3(b.x, y, z), Vector3(a.x, y, z)] as Array[Vector3]:
			target.add_vertex(corner, normal, Vector2(corner.x, corner.z), color)
		if is_floor:
			target.add_triangle(first, first + 3, first + 2)
			target.add_triangle(first, first + 2, first + 1)
		else:
			target.add_triangle(first, first + 2, first + 3)
			target.add_triangle(first, first + 1, first + 2)


static func add_floor_area(
	plan: BodyPlan, parts: PartSet, x_from: float, x_to: float, from: float, to: float, y: float
) -> void:
	var a: float = plan.z(from)
	var b: float = plan.z(to)
	parts.on(PartSet.FLOOR).add_quad(
		Vector3(x_from, y, a), Vector3(x_to, y, a), Vector3(x_to, y, b), Vector3(x_from, y, b),
		Rect2(x_from, from, x_to - x_from, to - from), FLOOR
	)


func _add_city_floor() -> void:
	var y: float = _spec.floor_height
	var from: float = _plan.side_from
	for axle: BusSpec.Axle in _plan.segment.axles:
		# In den Radhäusern liegt kein Boden, sonst schnitte er durch eingeschlagene Räder.
		var reach: float = _spec.wheel_radius + BodyPlan.ARCH_GAP
		add_floor_area(_plan, _parts, -1.22, 1.22, from, axle.station - reach, y)
		add_floor_area(
			_plan, _parts, -BodyMesher.WHEEL_WELL, BodyMesher.WHEEL_WELL, axle.station - reach, axle.station + reach, y
		)
		from = axle.station + reach
	add_floor_area(_plan, _parts, -1.22, 1.22, from, _plan.side_to, y)
	for panel: BodyPanel in _plan.panels():
		if panel.face >= BodyPanel.Face.FRONT:
			var end: float = _plan.side_from if panel == _plan.front else _plan.side_to
			add_end_plane(_parts, panel, y, _plan.z(end), true)
	# Zungen unter die Drehscheibe des Gelenks.
	if not _plan.is_first():
		_add_tongue(_plan.segment.front, -1.0)
	if not _plan.is_last():
		_add_tongue(_plan.segment.back, 1.0)
	for door: BusSpec.Door in _plan.doors():
		# Gelbe Einstiegskante.
		_parts.on(PartSet.RAIL).add_box(
			Vector3(1.19, y + 0.003, _plan.z(door.station)),
			Basis.from_scale(Vector3(0.03, 0.004, door.width * 0.5)), RAIL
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
			Vector3(riser.outer_x - 0.27, riser.height, riser.to - riser.from), 0.02, RISER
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
	_parts.on(PartSet.FLOOR).add_quad(corners[0], corners[1], corners[2], corners[3], Rect2(), FLOOR)


## Zum Radhaus hin und unten offen, sonst verdeckt der Kasten von außen das Rad.
func _add_wheel_boxes() -> void:
	var top: float = _spec.wheel_radius * 2.0 + BodyPlan.ARCH_GAP + 0.03
	var inner: float = BodyMesher.WHEEL_WELL - 0.02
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
				0.05, WALL_LOW, 3, Vector3(side, -1.0, 0.0)
			)


func _pole(x: float, station: float, from: float, to: float) -> void:
	_parts.on(PartSet.RAIL).add_tube(
		Vector3(x, from, _plan.z(station)), Vector3(x, to, _plan.z(station)), 0.0165, 0.0165, 12, RAIL
	)


## Stationen, zwischen denen die Haltestangen eines Wagenteils verlaufen.
static func rail_span(spec: BusSpec, index: int) -> Vector2:
	var segment: BusSpec.Segment = spec.segments[index]
	var is_last: bool = index == spec.segments.size() - 1
	return Vector2(segment.front + (2.35 if index == 0 else 0.3), segment.back - (1.0 if is_last else 0.3))


## Stationen der Halteschlaufen eines Wagenteils, auf beiden Seiten gleich.
static func strap_stations(spec: BusSpec, index: int) -> PackedFloat32Array:
	const SPACING: float = 0.7
	var span: Vector2 = rail_span(spec, index) + Vector2(0.5, -0.5)
	var count: int = floori((span.y - span.x) / SPACING)
	var result: PackedFloat32Array = []
	for number: int in count:
		result.append(span.x + (number + 0.5) * (span.y - span.x) / count)
	return result


func _add_rails() -> void:
	var floor_y: float = _spec.floor_height
	var height: float = floor_y + 1.92
	var from: float = rail_span(_spec, _plan.index).x
	var to: float = rail_span(_spec, _plan.index).y
	for side: float in [-1.0, 1.0] as Array[float]:
		var path: PackedVector3Array = [
			Vector3(side * 0.6, _ceiling, _plan.z(from)), Vector3(side * RAIL_X, height, _plan.z(from + 0.12)),
			Vector3(side * RAIL_X, height, _plan.z(to - 0.12)), Vector3(side * 0.6, _ceiling, _plan.z(to)),
		]
		ShapeKit.pipe(_parts.on(PartSet.RAIL), ShapeKit.rounded_path(path, 0.1), 0.016, 10, RAIL)
		var hangers: int = floori((to - from) / 1.5)
		for hanger: int in range(1, hangers):
			var station: float = lerpf(from, to, hanger / float(hangers))
			_parts.on(PartSet.RAIL).add_tube(
				Vector3(side * RAIL_X, height, _plan.z(station)),
				Vector3(side * (RAIL_X + 0.02), _ceiling, _plan.z(station)), 0.012, 0.012, 8, RAIL
			)
		_add_straps(side, height)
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


func _add_straps(side: float, height: float) -> void:
	for station: float in strap_stations(_spec, _plan.index):
		var z: float = _plan.z(station)
		var x: float = side * RAIL_X
		var target: SurfaceBuilder = _parts.on(PartSet.PLASTIC)
		target.add_box(
			Vector3(x, height - 0.07, z), Basis.from_scale(Vector3(0.003, 0.085, 0.014)), DARK
		)
		var grip: PackedVector3Array = [
			Vector3(x, height - 0.15, z), Vector3(x, height - 0.25, z - 0.06),
			Vector3(x, height - 0.25, z + 0.06),
		]
		ShapeKit.pipe(target, grip, 0.009, 6, WALL_HIGH, true)


func _add_stop_button(place: Vector3) -> void:
	ShapeKit.rounded_box(
		_parts.on(PartSet.PLASTIC), Transform3D(Basis.IDENTITY, place), Vector3(0.055, 0.12, 0.055), 0.015,
		RAIL
	)
	for side: float in [-1.0, 1.0] as Array[float]:
		ShapeKit.rounded_box(
			_parts.on(PartSet.BUTTON), Transform3D(Basis.IDENTITY, place + Vector3(side * 0.028, 0.02, 0.0)),
			Vector3(0.012, 0.035, 0.035), 0.005, Color.WHITE
		)
		SymbolSheet.add(
			_parts.on(PartSet.SYMBOL),
			Transform3D(Basis(Vector3.UP, side * PI * 0.5), place + Vector3(side * 0.0283, -0.028, 0.0)), 0.03,
			SymbolSheet.Symbol.STOP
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
				Basis.from_scale(Vector3(0.31, 0.33, 0.012)), WALL_LOW
			)


## Senkrechte Glasscheibe quer zum Bus.
static func add_glass(parts: PartSet, low: Vector3, high: Vector3) -> void:
	var size: Vector2 = Vector2(absf(high.x - low.x), high.y - low.y)
	parts.on(PartSet.WINDSCREEN).add_quad(
		Vector3(low.x, high.y, low.z), high, Vector3(high.x, low.y, low.z), low,
		Rect2(Vector2.ZERO, size), Color(size.x * 0.1, size.y * 0.1, 0.0)
	)


## Bildschirm für die Fahrgäste, der vorn in jedem Wagenteil von der Decke hängt.
func _add_passenger_screen() -> void:
	const BEZEL: float = 0.022
	const DEPTH: float = 0.055
	var width: float = 0.76 if _is_coach() else 1.0
	var height: float = width * PassengerScreen.EXTENT.y / PassengerScreen.EXTENT.x
	var station: float = _plan.segment.front + 0.16
	if _plan.is_first():
		station = CoachInterior.FLOOR_START if _is_coach() else 2.2
	var place: Vector3 = Vector3(0.0, _ceiling - 0.02 - BEZEL - height * 0.5, _plan.z(station))
	ShapeKit.rounded_box(
		_parts.on(PartSet.PLASTIC), Transform3D(Basis.IDENTITY, place),
		Vector3(width + BEZEL * 2.0, height + BEZEL * 2.0, DEPTH), 0.012, DARK, 3
	)
	for side: float in [-1.0, 1.0] as Array[float]:
		_parts.on(PartSet.PLASTIC).add_box(
			Vector3(side * width * 0.32, _ceiling - 0.012, place.z), Basis.from_scale(Vector3(0.05, 0.016, 0.02)), DARK
		)
	var face: Vector3 = place + Vector3(0.0, 0.0, DEPTH * 0.5 + 0.0015)
	var half: Vector3 = Vector3(width * 0.5, 0.0, 0.0)
	var up: Vector3 = Vector3(0.0, height * 0.5, 0.0)
	_parts.on(PartSet.SCREEN).add_quad(
		face - half + up, face + half + up, face + half - up, face - half - up, Rect2(0.0, 0.0, 1.0, 1.0)
	)
