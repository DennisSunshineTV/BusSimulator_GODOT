class_name BodyMesher
extends RefCounted
## Baut die Außenseite eines Wagenteils.

const _BLACK: Color = Color(0.035, 0.036, 0.04)
const _DARK: Color = Color(0.075, 0.077, 0.08)
const _GREY: Color = Color(0.3, 0.31, 0.32)
const _GLASS_OVERLAP: float = 0.047
const _PORTAL_HALF: float = 1.02
const PORTAL_TOP: float = 2.32

var _plan: BodyPlan
var _spec: BusSpec
var _parts: PartSet


static func build(plan: BodyPlan) -> PartSet:
	var mesher: BodyMesher = BodyMesher.new()
	mesher._plan = plan
	mesher._spec = plan.spec
	mesher._parts = PartSet.new()
	mesher._build()
	return mesher._parts


func _build() -> void:
	var white: Callable = func(_y: float) -> Color: return Color.WHITE
	for panel: BodyPanel in _plan.panels():
		panel.fill(_parts.on(PartSet.PAINT), white)
		panel.add_reveals(_parts.on(PartSet.TRIM), -BodyShape.LINING, 0.0, _BLACK)
		for window: Rect2 in _plan.windows(panel):
			var pane: Rect2 = window.grow(_GLASS_OVERLAP)
			var material: StringName = PartSet.GLASS
			if panel == _plan.front or (panel == _plan.left and _is_driver_window(window)):
				material = PartSet.WINDSCREEN
			_add_pane(panel, pane, material)
	_add_roof()
	_add_wheel_wells()
	_add_underbody()
	_add_side_markers()
	if _plan.is_first():
		_add_front()
	else:
		_add_portal(_plan.segment.front, -1.0)
	if _plan.is_last():
		_add_rear()
	else:
		_add_portal(_plan.segment.back, 1.0)
	RoofMesher.build(_plan, _parts)


func _is_driver_window(window: Rect2) -> bool:
	return _plan.is_first() and window.position.x < 0.2


## Scheibe; COLOR trägt ihre Breite und Höhe für den schwarzen Klebestreifen.
func _add_pane(panel: BodyPanel, area: Rect2, material: StringName) -> void:
	panel.patch(
		_parts.on(material), area, 0.05, 0.004, Color(area.size.x * 0.1, area.size.y * 0.1, 0.0)
	)


func _add_roof() -> void:
	var target: SurfaceBuilder = _parts.on(PartSet.PAINT)
	var top: float = _plan.shape.roof
	var edge: float = BodyShape.HALF_WIDTH - _plan.shape.inset(top)
	var from: float = _plan.z(_plan.side_from)
	var to: float = _plan.z(_plan.side_to)
	target.add_quad(
		Vector3(edge, top, from), Vector3(edge, top, to), Vector3(-edge, top, to),
		Vector3(-edge, top, from), Rect2(_plan.side_from, top + 1.0, _plan.side_to - _plan.side_from, 0.0)
	)
	for panel: BodyPanel in _plan.panels():
		if panel.face < BodyPanel.Face.FRONT:
			continue
		const STEPS: int = 22
		var center: Vector3 = Vector3(0.0, top, from if panel.face == BodyPanel.Face.FRONT else to)
		var first: int = target.add_vertex(center, Vector3.UP, Vector2(0.0, top + 1.0))
		for step: int in STEPS + 1:
			var u: float = panel.length * step / STEPS
			target.add_vertex(
				panel.point(u, top), Vector3.UP, Vector2(panel.station_of(u), top + 1.0)
			)
		for step: int in STEPS:
			target.add_triangle(first, first + step + 2, first + step + 1)


## Radhäuser: Tunnel über dem Rad und Innenwand.
func _add_wheel_wells() -> void:
	var target: SurfaceBuilder = _parts.on(PartSet.TRIM)
	const SEGMENTS: int = 14
	for arch: BusSpec.Axle in _plan.segment.axles:
		var radius: float = _spec.wheel_radius + BodyPlan.ARCH_GAP
		var hub: Vector3 = Vector3(0.0, _spec.wheel_radius, _plan.z(arch.station))
		for side: float in [-1.0, 1.0] as Array[float]:
			var outer: float = side * (BodyShape.HALF_WIDTH - 0.004)
			var inner: float = side * wheel_well_depth()
			var points: PackedVector2Array = [Vector2(radius, BodyShape.BOTTOM - _spec.wheel_radius)]
			for step: int in SEGMENTS + 1:
				points.append(Vector2.from_angle(PI * step / SEGMENTS) * radius)
			points.append(Vector2(-radius, BodyShape.BOTTOM - _spec.wheel_radius))
			for step: int in points.size() - 1:
				var a: Vector3 = hub + Vector3(0.0, points[step].y, points[step].x)
				var b: Vector3 = hub + Vector3(0.0, points[step + 1].y, points[step + 1].x)
				var o: Vector3 = Vector3(outer, 0.0, 0.0)
				var i: Vector3 = Vector3(inner, 0.0, 0.0)
				if side > 0.0:
					target.add_quad(a + o, b + o, b + i, a + i, Rect2(), _BLACK)
				else:
					target.add_quad(a + i, b + i, b + o, a + o, Rect2(), _BLACK)
			var facing: Basis = Basis(Vector3.UP, side * PI * 0.5)
			var wall: PackedVector2Array = []
			for point: Vector2 in points:
				wall.append(Vector2(-side * point.x, point.y))
			target.add_polygon(
				wall, Transform3D(facing, Vector3(inner, hub.y, hub.z)), _BLACK
			)


## Abstand der Radhaus-Innenwand von der Fahrzeugmitte.
static func wheel_well_depth() -> float:
	return 0.56


func _add_underbody() -> void:
	var target: SurfaceBuilder = _parts.on(PartSet.TRIM)
	var radius: float = _spec.wheel_radius + BodyPlan.ARCH_GAP
	var from: float = _plan.segment.front + (0.25 if _plan.is_first() else 0.0)
	var end: float = _plan.segment.back - (0.1 if _plan.is_last() else 0.0)
	for axle: BusSpec.Axle in _plan.segment.axles:
		_add_bottom(target, from, axle.station - radius, 1.22)
		_add_bottom(target, axle.station - radius, axle.station + radius, wheel_well_depth())
		from = axle.station + radius
		var hub: Vector3 = Vector3(0.0, _spec.wheel_radius - 0.06, _plan.z(axle.station))
		target.add_tube(hub - Vector3.RIGHT * 0.95, hub + Vector3.RIGHT * 0.95, 0.09, 0.09, 10, _DARK)
	_add_bottom(target, from, end, 1.22)


func _add_bottom(target: SurfaceBuilder, from: float, to: float, half: float) -> void:
	var a: float = _plan.z(from)
	var b: float = _plan.z(to)
	var y: float = BodyShape.BOTTOM
	target.add_quad(
		Vector3(half, y, a), Vector3(-half, y, a), Vector3(-half, y, b), Vector3(half, y, b),
		Rect2(), _BLACK
	)


## Offene Stirnwand am Gelenk.
func _add_portal(station: float, facing: float) -> void:
	var target: SurfaceBuilder = _parts.on(PartSet.TRIM)
	var levels: PackedFloat32Array = _plan.shape.rows()
	levels.append(_spec.floor_height)
	levels.append(PORTAL_TOP)
	levels.sort()
	var z: float = _plan.z(station)
	for index: int in levels.size() - 1:
		var low: float = levels[index]
		var high: float = levels[index + 1]
		if high - low < 0.001:
			continue
		var x_low: float = BodyShape.HALF_WIDTH - _plan.shape.inset(low)
		var x_high: float = BodyShape.HALF_WIDTH - _plan.shape.inset(high)
		var is_open: bool = low >= _spec.floor_height - 0.001 and high <= PORTAL_TOP + 0.001
		var inner: float = _PORTAL_HALF if is_open else 0.0
		for side: float in [-1.0, 1.0] as Array[float]:
			var a: Vector3 = Vector3(side * inner, high, z)
			var b: Vector3 = Vector3(side * x_high, high, z)
			var c: Vector3 = Vector3(side * x_low, low, z)
			var d: Vector3 = Vector3(side * inner, low, z)
			if side * facing > 0.0:
				target.add_quad(a, b, c, d, Rect2(), _BLACK)
			else:
				target.add_quad(b, a, d, c, Rect2(), _BLACK)


func _add_side_markers() -> void:
	for panel: BodyPanel in [_plan.left, _plan.right] as Array[BodyPanel]:
		var count: int = maxi(1, floori(panel.length / 2.8))
		for number: int in count:
			var u: float = panel.length * (number + 0.5) / count
			var is_blocked: bool = false
			for arch: BodyPanel.Arch in panel.arches:
				is_blocked = is_blocked or absf(arch.u - u) < arch.radius + 0.1
			for hole: Rect2 in panel.holes:
				is_blocked = is_blocked or hole.grow(0.1).has_point(Vector2(u, 0.72))
			if not is_blocked:
				panel.raised(
					_parts.on(PartSet.REFLECTOR), Rect2(u - 0.05, 0.7, 0.1, 0.035), 0.01, 0.008,
					Color(1.0, 0.45, 0.02)
				)


func _add_front() -> void:
	var front: BodyPanel = _plan.front
	var trim: SurfaceBuilder = _parts.on(PartSet.TRIM)
	var half: float = front.length * 0.5
	# Stoßfänger mit Lufteinlass.
	front.raised(trim, Rect2(0.25, 0.31, front.length - 0.5, 0.2), 0.05, 0.012, _DARK)
	for slat: int in 4:
		front.raised(
			trim, Rect2(half - 0.55, 0.335 + slat * 0.042, 1.1, 0.018), 0.006, 0.022, _BLACK
		)
	_add_plate(front, half, 0.56)
	for side: float in [-1.0, 1.0] as Array[float]:
		_add_headlight(front, front.at_x(side * 0.88), side)
	_add_display(front, _plan.front_display_area(), Rect2(0.0, 0.0, 1.0, 1.0))
	_add_wipers()
	MirrorMesher.build(_plan, _parts)


## Zweispaltiger LED-Scheinwerfer hinter Klarglas.
func _add_headlight(front: BodyPanel, u: float, side: float) -> void:
	var trim: SurfaceBuilder = _parts.on(PartSet.TRIM)
	var housing: Rect2 = Rect2(u - 0.25, 0.6, 0.5, 0.2)
	front.raised(trim, housing, 0.06, 0.006, _BLACK)
	for lens: int in 2:
		var center: float = u + (lens - 0.5) * 0.2
		var place: Transform3D = front.frame(center, 0.71, 0.008)
		var axis: Transform3D = place * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
		ShapeKit.lathe(
			_parts.on(PartSet.STEEL), axis,
			[Vector2(0.056, 0.004), Vector2(0.066, 0.006), Vector2(0.07, -0.002)], 28, _GREY
		)
		var glow: StringName = PartSet.HEADLIGHT if lens == 0 or _spec.id == BusSpec.Id.COACH else PartSet.DAYLIGHT
		ShapeKit.lathe(
			_parts.on(glow), axis,
			[Vector2(0.0, 0.016), Vector2(0.03, 0.013), Vector2(0.056, 0.004)], 28, Color.WHITE
		)
	front.raised(
		_parts.on(PartSet.DAYLIGHT), Rect2(u - 0.22, 0.622, 0.44, 0.016), 0.007, 0.012, Color.WHITE
	)
	var indicator: StringName = PartSet.INDICATOR_RIGHT if side > 0.0 else PartSet.INDICATOR_LEFT
	front.raised(
		_parts.on(indicator), Rect2(u - 0.2, 0.776, 0.4, 0.014), 0.006, 0.012, Color.WHITE
	)


func _add_plate(panel: BodyPanel, u: float, y: float) -> void:
	panel.raised(_parts.on(PartSet.TRIM), Rect2(u - 0.265, y - 0.005, 0.53, 0.122), 0.012, 0.012, _BLACK)
	panel.raised(
		_parts.on(PartSet.TRIM), Rect2(u - 0.26, y, 0.52, 0.112), 0.01, 0.016, Color(0.86, 0.86, 0.84)
	)
	panel.patch(
		_parts.on(PartSet.TRIM), Rect2(u - 0.255, y + 0.005, 0.04, 0.102), 0.006, 0.018,
		Color(0.02, 0.1, 0.5)
	)


## Leuchtfeld in schwarzem Gehäuse hinter der Scheibe.
func _add_display(panel: BodyPanel, area: Rect2, uv: Rect2) -> void:
	panel.patch(_parts.on(PartSet.TRIM), area.grow_individual(0.32, 0.03, 0.32, 0.08), 0.0, -0.045, _BLACK)
	panel.patch(
		_parts.on(PartSet.PLASTIC), area.grow_individual(0.32, 0.03, 0.32, 0.08), 0.0, -0.09,
		Color(0.12, 0.12, 0.125), true
	)
	var target: SurfaceBuilder = _parts.on(PartSet.DISPLAY)
	var first: int = target.uvs.size()
	panel.patch(target, area, 0.0, -0.04)
	for at: int in range(first, target.uvs.size()):
		target.uvs[at] = uv.position + target.uvs[at] / area.size * uv.size


func _add_wipers() -> void:
	var front: BodyPanel = _plan.front
	var trim: SurfaceBuilder = _parts.on(PartSet.TRIM)
	var sill: float = _plan.windscreen_area().position.y
	for side: float in [-1.0, 1.0] as Array[float]:
		var pivot: float = front.at_x(side * 0.12)
		var tip: float = front.at_x(side * 0.62)
		var arm: PackedVector3Array = [
			front.point(pivot, sill - 0.06, 0.01), front.point(pivot, sill - 0.05, 0.05),
			front.point(lerpf(pivot, tip, 0.5), sill + 0.03, 0.045), front.point(tip, sill + 0.09, 0.03),
		]
		ShapeKit.pipe(trim, ShapeKit.rounded_path(arm, 0.05), 0.009, 6, _DARK)
		var blade: PackedVector3Array = []
		for step: int in 9:
			var share: float = step / 8.0
			blade.append(front.point(
				lerpf(front.at_x(side * 0.2), front.at_x(side * 1.02), share),
				sill + lerpf(0.055, 0.125, share), 0.016
			))
		ShapeKit.pipe(trim, blade, 0.008, 5, _BLACK)


func _add_rear() -> void:
	var rear: BodyPanel = _plan.rear
	var trim: SurfaceBuilder = _parts.on(PartSet.TRIM)
	var half: float = rear.length * 0.5
	rear.raised(trim, Rect2(0.12, 0.31, rear.length - 0.24, 0.2), 0.04, 0.012, _DARK)
	# Motorraumklappe mit Lüftungsgitter.
	_add_seam(rear, Rect2(half - 0.86, 0.56, 1.72, 0.9))
	if _spec.drive == BusSpec.Drive.DIESEL:
		rear.raised(trim, Rect2(half - 0.6, 1.02, 1.2, 0.34), 0.03, 0.004, _BLACK)
		for slat: int in 9:
			rear.raised(
				trim, Rect2(half - 0.57, 1.04 + slat * 0.035, 1.14, 0.014), 0.004, 0.016, _DARK
			)
	_add_plate(rear, half, 0.66)
	for side: float in [-1.0, 1.0] as Array[float]:
		var u: float = rear.at_x(side * 1.08)
		rear.raised(trim, Rect2(u - 0.085, 0.62, 0.17, 0.82), 0.06, 0.006, _BLACK)
		var lamps: Array[StringName] = [
			PartSet.REVERSE, PartSet.INDICATOR_RIGHT if side > 0.0 else PartSet.INDICATOR_LEFT,
			PartSet.BRAKE, PartSet.TAIL, PartSet.TAIL,
		]
		for lamp: int in lamps.size():
			var place: Transform3D = rear.frame(u, 0.71 + lamp * 0.16, 0.008)
			ShapeKit.lathe(
				_parts.on(lamps[lamp]),
				place * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO),
				[Vector2(0.0, 0.02), Vector2(0.04, 0.017), Vector2(0.06, 0.008), Vector2(0.066, -0.002)],
				24, Color.WHITE
			)
		rear.raised(
			_parts.on(PartSet.REFLECTOR), Rect2(u - 0.06, 0.53, 0.12, 0.05), 0.01, 0.01,
			Color(0.8, 0.01, 0.01)
		)
	var top: float = _spec.window_top
	rear.raised(
		_parts.on(PartSet.BRAKE), Rect2(half - 0.2, top + 0.09, 0.4, 0.025), 0.01, 0.01, Color.WHITE
	)
	_add_display(rear, Rect2(half - 0.75, top - 0.25, 0.42, 0.19), Rect2(0.0, 0.0, 0.2, 1.0))


## Fuge um eine Klappe.
func _add_seam(panel: BodyPanel, area: Rect2) -> void:
	const WIDTH: float = 0.008
	var trim: SurfaceBuilder = _parts.on(PartSet.TRIM)
	var edges: Array[Rect2] = [
		Rect2(area.position.x, area.position.y, area.size.x, WIDTH),
		Rect2(area.position.x, area.end.y, area.size.x, WIDTH),
		Rect2(area.position.x, area.position.y, WIDTH, area.size.y),
		Rect2(area.end.x, area.position.y, WIDTH, area.size.y + WIDTH),
	]
	for edge: Rect2 in edges:
		panel.patch(trim, edge, 0.0, 0.0015, _BLACK)
