class_name SideMesher
extends RefCounted
## Einzelheiten der Seitenwände: Radlaufleisten, Klappfenster, Klappen, Leuchten, Gitter.

const _AMBER: Color = Color(1.0, 0.45, 0.02)
const _HOPPER_LINE: float = 0.36


static func build(plan: BodyPlan, parts: PartSet) -> void:
	for panel: BodyPanel in [plan.left, plan.right] as Array[BodyPanel]:
		_add_arch_trims(plan, parts, panel)
		_add_markers(parts, panel)
		_add_hopper_windows(plan, parts, panel)
	if plan.is_first():
		_add_indicators(plan, parts)
		_add_filler_flap(plan, parts)
	if plan.is_last():
		_add_vents(plan, parts)


## Gummileiste um den Radausschnitt.
static func _add_arch_trims(plan: BodyPlan, parts: PartSet, panel: BodyPanel) -> void:
	const STEPS: int = 24
	for arch: BodyPanel.Arch in panel.arches:
		var path: PackedVector3Array = [panel.point(arch.u - arch.radius, BodyShape.BOTTOM, 0.002)]
		for step: int in STEPS + 1:
			var turn: Vector2 = Vector2.from_angle(PI - PI * step / STEPS) * (arch.radius + 0.004)
			path.append(panel.point(arch.u + turn.x, arch.center_y + turn.y, 0.002))
		path.append(panel.point(arch.u + arch.radius, BodyShape.BOTTOM, 0.002))
		ShapeKit.pipe(parts.on(PartSet.TRIM), path, 0.014, 7, FittingKit.DARK)
	if plan.spec.id == BusSpec.Id.COACH:
		return
	# Schrammleiste über den Rädern und zwischen ihnen.
	var y: float = 0.985 - plan.spec.wheel_radius + 0.49
	var from: float = 0.05
	var blocked: Array[Vector2] = []
	for hole: Rect2 in panel.holes:
		if hole.position.y < y and hole.end.y > y:
			blocked.append(Vector2(hole.position.x - 0.03, hole.end.x + 0.03))
	blocked.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	blocked.append(Vector2(panel.length - 0.05, INF))
	for gap: Vector2 in blocked:
		if gap.x - from > 0.3:
			panel.raised(
				parts.on(PartSet.TRIM), Rect2(from, y - 0.022, gap.x - from, 0.022), 0.008, 0.012, FittingKit.DARK
			)
		from = gap.y


static func _add_markers(parts: PartSet, panel: BodyPanel) -> void:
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
				parts.on(PartSet.REFLECTOR), Rect2(u - 0.05, 0.7, 0.1, 0.035), 0.01, 0.008, _AMBER
			)


## Jedes zweite breite Fenster hat oben eine Lüftungsklappe.
static func _add_hopper_windows(plan: BodyPlan, parts: PartSet, panel: BodyPanel) -> void:
	if plan.spec.id == BusSpec.Id.COACH:
		return
	var trim: SurfaceBuilder = parts.on(PartSet.TRIM)
	var number: int = 0
	for window: Rect2 in plan.windows(panel):
		if window.size.x < 1.05:
			continue
		number += 1
		if number % 2 == 0:
			continue
		var line: float = window.end.y - _HOPPER_LINE
		var bar: Rect2 = Rect2(window.position.x + 0.02, line, window.size.x - 0.04, 0.034)
		panel.raised(trim, bar, 0.0, 0.012, FittingKit.BLACK)
		panel.patch(trim, bar, 0.0, -0.012, FittingKit.BLACK, true)
		var pane: Rect2 = Rect2(bar.position.x, line, bar.size.x, window.end.y - line - 0.015)
		for edge: Rect2 in [
			Rect2(pane.position.x, pane.position.y, 0.022, pane.size.y),
			Rect2(pane.end.x - 0.022, pane.position.y, 0.022, pane.size.y),
			Rect2(pane.position.x, pane.end.y - 0.022, pane.size.x, 0.022),
		] as Array[Rect2]:
			panel.raised(trim, edge, 0.0, 0.009, FittingKit.BLACK)
		# Griff innen.
		panel.patch(
			trim, Rect2(window.get_center().x - 0.05, line + 0.03, 0.1, 0.02), 0.0, -0.03, FittingKit.DARK, true
		)


## Seitliche Blinkleuchten hinter der Vorderachse.
static func _add_indicators(plan: BodyPlan, parts: PartSet) -> void:
	var station: float = plan.segment.axles[0].station - plan.spec.wheel_radius - 0.32
	var y: float = 0.86 if plan.spec.id != BusSpec.Id.COACH else 1.12
	for panel: BodyPanel in [plan.left, plan.right] as Array[BodyPanel]:
		var place: float = station
		if panel == plan.right:
			# Rechts sitzt vor dem Rad die Tür, dort rückt die Leuchte dahinter.
			place = plan.segment.axles[0].station + plan.spec.wheel_radius + 0.3
		var u: float = panel.at_station(place)
		panel.raised(parts.on(PartSet.TRIM), Rect2(u - 0.062, y - 0.022, 0.124, 0.044), 0.018, 0.008, FittingKit.BLACK)
		panel.raised(
			parts.on(PartSet.INDICATOR_LEFT if panel == plan.left else PartSet.INDICATOR_RIGHT),
			Rect2(u - 0.052, y - 0.012, 0.104, 0.024), 0.01, 0.014, Color.WHITE
		)


## Tankklappe beziehungsweise Ladeanschluss.
static func _add_filler_flap(plan: BodyPlan, parts: PartSet) -> void:
	var panel: BodyPanel = plan.left
	var station: float = plan.segment.axles[0].station + plan.spec.wheel_radius + 0.55
	var u: float = panel.at_station(station)
	FittingKit.add_seam(parts, panel, Rect2(u - 0.11, 0.66, 0.22, 0.22))
	if plan.spec.drive == BusSpec.Drive.ELECTRIC:
		SymbolSheet.add(
			parts.on(PartSet.SYMBOL), panel.frame(u, 0.77, 0.003), 0.13, SymbolSheet.Symbol.ELECTRIC,
			Color(0.04, 0.42, 0.18)
		)
	else:
		panel.raised(parts.on(PartSet.TRIM), Rect2(u + 0.06, 0.755, 0.03, 0.03), 0.012, 0.004, FittingKit.BLACK)


## Kühlergitter an der linken Wagenecke.
static func _add_vents(plan: BodyPlan, parts: PartSet) -> void:
	if plan.spec.drive == BusSpec.Drive.ELECTRIC:
		return
	var relief: ReliefMesher = ReliefMesher.new(plan.left)
	var to: float = plan.side_to - 0.12
	FittingKit.add_louvres(parts, relief, Rect2(to - 0.95, 0.6, 0.95, 0.32), 0.003, 0.036)
