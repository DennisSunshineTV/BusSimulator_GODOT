class_name BodyMesher
extends RefCounted
## Baut die Außenseite eines Wagenteils.

const _BLACK: Color = Color(0.035, 0.036, 0.04)
const _DARK: Color = Color(0.075, 0.077, 0.08)
const GLASS_OVERLAP: float = 0.047
const _PORTAL_HALF: float = 1.02
const PORTAL_TOP: float = 2.32
## Abstand der Radhaus-Innenwand von der Fahrzeugmitte. Eingeschlagen reicht das Rad fast bis dorthin.
const WHEEL_WELL: float = 0.56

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
	for panel: BodyPanel in _plan.panels():
		# Rot kennzeichnet dem Lack die Seitenwände; nur sie haben Klappenfugen.
		var tint: Color = Color.WHITE if panel.face < BodyPanel.Face.FRONT else Color.BLACK
		panel.fill(_parts.on(PartSet.PAINT), func(_spot: Vector2) -> Color: return tint)
		panel.add_reveals(_parts.on(PartSet.TRIM), -BodyShape.LINING, 0.0, _BLACK)
		for window: Rect2 in _plan.windows(panel):
			var pane: Rect2 = window.grow(GLASS_OVERLAP)
			var material: StringName = PartSet.GLASS
			if panel == _plan.front:
				material = PartSet.WIPED_GLASS
			elif panel == _plan.left and _is_driver_window(window):
				material = PartSet.WINDSCREEN
			_add_pane(panel, pane, material)
	_add_roof()
	_add_wheel_wells()
	_add_underbody()
	SideMesher.build(_plan, _parts)
	if _plan.is_first():
		FrontMesher.build(_plan, _parts)
		MirrorMesher.build(_plan, _parts)
	else:
		_add_portal(_plan.segment.front, -1.0)
	if _plan.is_last():
		RearMesher.build(_plan, _parts)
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
			var inner: float = side * WHEEL_WELL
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


func _add_underbody() -> void:
	var target: SurfaceBuilder = _parts.on(PartSet.TRIM)
	var radius: float = _spec.wheel_radius + BodyPlan.ARCH_GAP
	var from: float = _plan.segment.front + (0.25 if _plan.is_first() else 0.0)
	var end: float = _plan.segment.back - (0.1 if _plan.is_last() else 0.0)
	for axle: BusSpec.Axle in _plan.segment.axles:
		_add_bottom(target, from, axle.station - radius, 1.22)
		_add_bottom(target, axle.station - radius, axle.station + radius, WHEEL_WELL)
		from = axle.station + radius
		var hub: Vector3 = Vector3(0.0, _spec.wheel_radius - 0.06, _plan.z(axle.station))
		_add_axle(target, hub, axle.steered)
	_add_bottom(target, from, end, 1.22)


## Achse in den Radhäusern; dazwischen liegt der Wagenboden tiefer als die Radmitte. Am gelenkten Rad
## ist sie schlank, weil der eingeschlagene Reifen dicht daran vorbeischwenkt.
func _add_axle(target: SurfaceBuilder, hub: Vector3, is_steered: bool) -> void:
	const THICK: float = 0.09
	var slim: float = 0.035 if is_steered else THICK
	for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT] as Array[Vector3]:
		var from: Vector3 = hub + side * WHEEL_WELL
		var to: Vector3 = from + side * 0.1
		target.add_tube(from, to, THICK, slim, 10, _DARK)
		target.add_tube(to, hub + side * 1.0, slim, slim, 10, _DARK)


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
