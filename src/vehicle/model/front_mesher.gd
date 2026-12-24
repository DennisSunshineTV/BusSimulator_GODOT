class_name FrontMesher
extends RefCounted
## Bug des Busses: Blende unter der Frontscheibe, Scheinwerfer, Stoßfänger, Anzeige, Spiegel.

const PLATE_LIFT: float = 0.036


## Linien der Bugpartie: Stützpunkte aus Abstand zur Wagenmitte und Höhe.
class Style:
	extends RefCounted
	var mask_low: PackedVector2Array
	var mask_top: float
	var lamp_from: float
	var lamp_to: float
	var lamp_low: PackedVector2Array
	var lamp_high: PackedVector2Array
	var bumper_top: PackedVector2Array
	var grille: Rect2
	var emblem_height: float
	var plate_y: float


static func style_of(plan: BodyPlan) -> Style:
	var edge: float = plan.front.length * 0.5 - 0.02
	var style: Style = Style.new()
	style.lamp_from = 0.7
	style.lamp_to = edge - 0.05
	style.mask_top = plan.windscreen_area().position.y - BodyMesher.GLASS_OVERLAP - 0.004
	if plan.spec.id == BusSpec.Id.COACH:
		style.mask_low = [
			Vector2(0.0, 1.13), Vector2(0.42, 1.11), Vector2(0.66, 0.86), Vector2(0.84, 0.775), Vector2(edge, 0.8),
		]
		style.lamp_low = [Vector2(0.7, 0.815), Vector2(edge, 0.86)]
		style.lamp_high = [Vector2(0.7, 0.945), Vector2(1.05, 1.0), Vector2(edge, 1.1)]
		style.bumper_top = [
			Vector2(0.0, 0.64), Vector2(0.5, 0.635), Vector2(0.8, 0.6), Vector2(edge, 0.62),
		]
		style.grille = Rect2(-0.62, 0.39, 1.24, 0.17)
		style.emblem_height = 1.215
		style.plate_y = 0.42
	else:
		style.mask_low = [
			Vector2(0.0, 0.8), Vector2(0.44, 0.79), Vector2(0.64, 0.63), Vector2(0.8, 0.585), Vector2(edge, 0.6),
		]
		style.lamp_low = [Vector2(0.7, 0.62), Vector2(edge, 0.645)]
		style.lamp_high = [Vector2(0.7, 0.75), Vector2(1.05, 0.79), Vector2(edge, 0.86)]
		style.bumper_top = [
			Vector2(0.0, 0.6), Vector2(0.45, 0.595), Vector2(0.75, 0.55), Vector2(edge, 0.555),
		]
		style.grille = Rect2(-0.62, 0.375, 1.24, 0.15)
		style.emblem_height = 0.866
		style.plate_y = 0.392
	return style


static func build(plan: BodyPlan, parts: PartSet) -> void:
	var style: Style = style_of(plan)
	var whole: ReliefMesher = ReliefMesher.new(plan.front)
	_add_mask(plan, parts, whole, style)
	_add_bumper(plan, parts, whole, style)
	for side: float in [-1.0, 1.0] as Array[float]:
		_add_headlight(parts, ReliefMesher.new(plan.front, side), style, side)
	FittingKit.add_display(parts, plan.front, plan.front_display_area(), Rect2(0.0, 0.0, 1.0, 1.0))


## Spiegelt Stützpunkte auf die andere Wagenhälfte.
static func _both_sides(points: PackedVector2Array) -> PackedVector2Array:
	var result: PackedVector2Array = []
	for index: int in range(points.size() - 1, 0, -1):
		result.append(Vector2(-points[index].x, points[index].y))
	result.append_array(points)
	return result


## Hochglänzende schwarze Blende; sie fasst außen die Scheinwerfer ein.
static func _add_mask(plan: BodyPlan, parts: PartSet, whole: ReliefMesher, style: Style) -> void:
	var edge: float = plan.front.length * 0.5 - 0.02
	whole.pad(
		parts.on(PartSet.GLOSS), -edge, edge, _both_sides(style.mask_low),
		[Vector2(0.0, style.mask_top)], 0.006, 0.008, FittingKit.GLOSS
	)
	var y: float = style.emblem_height
	for side: float in [-1.0, 1.0] as Array[float]:
		whole.strip(
			parts.on(PartSet.CHROME), [Vector2(side * 0.075, y), Vector2(side * 0.56, y)], 0.0055, 0.007,
			FittingKit.SATIN
		)
	SymbolSheet.add(
		parts.on(PartSet.SYMBOL), whole.frame(0.0, y, 0.009), 0.115, SymbolSheet.Symbol.EMBLEM,
		Color(0.7, 0.72, 0.75)
	)


## Dreiteiliger Stoßfänger mit Lufteinlass, Nebelleuchten und dunkler Lippe.
static func _add_bumper(plan: BodyPlan, parts: PartSet, whole: ReliefMesher, style: Style) -> void:
	var edge: float = plan.front.length * 0.5 - 0.015
	var trim: SurfaceBuilder = parts.on(PartSet.TRIM)
	whole.pad(
		parts.on(PartSet.PAINT), -edge, edge, [Vector2(0.0, 0.335)], _both_sides(style.bumper_top), 0.026,
		0.03, Color.BLACK
	)
	whole.pad(
		trim, -edge, edge, [Vector2(0.0, 0.302)], [Vector2(0.0, 0.368)], 0.034, 0.022, FittingKit.DARK
	)
	FittingKit.add_louvres(parts, whole, style.grille, 0.029, 0.03)
	FittingKit.add_plate(parts, whole, style.plate_y, PLATE_LIFT)
	for side: float in [-1.0, 1.0] as Array[float]:
		var half: ReliefMesher = ReliefMesher.new(plan.front, side)
		# Teilungsfuge des Stoßfängers.
		var seam: float = 0.71
		half.plate(
			trim, Rect2(seam, 0.36, 0.006, SurfaceKit.curve_at(style.bumper_top, seam) - 0.375), 0.0275,
			0.002, FittingKit.BLACK
		)
		half.plate(parts.on(PartSet.GLOSS), Rect2(0.79, 0.39, 0.33, 0.1), 0.029, 0.02, FittingKit.GLOSS)
		FittingKit.add_module(parts, half, PartSet.FOG_LIGHT, Vector2(0.865, 0.44), 0.03, 0.03)
		for slat: int in 3:
			half.plate(trim, Rect2(0.93, 0.412 + slat * 0.022, 0.17, 0.01), 0.036, 0.005, FittingKit.DARK)
	# Abdeckung der Abschleppöse.
	FittingKit.add_seam(
		parts, plan.front, Rect2(whole.u(-0.66), style.bumper_top[1].y - 0.062, 0.07, 0.04), 0.0275
	)


## LED-Scheinwerfer: drei Linsen, umlaufender Lichtleiter und Blinkleiste unter Klarglas.
static func _add_headlight(
	parts: PartSet, half: ReliefMesher, style: Style, side: float
) -> void:
	var from: float = style.lamp_from
	var to: float = style.lamp_to
	half.pad(
		parts.on(PartSet.GLOSS), from, to, style.lamp_low, style.lamp_high, 0.011, 0.02,
		Color(0.03, 0.031, 0.034)
	)
	var low: Callable = func(d: float) -> float: return SurfaceKit.curve_at(style.lamp_low, d)
	var high: Callable = func(d: float) -> float: return SurfaceKit.curve_at(style.lamp_high, d)
	for lens: int in 3:
		var d: float = from + 0.105 + lens * 0.118
		var bottom: float = low.call(d)
		var top: float = high.call(d)
		FittingKit.add_module(
			parts, half, PartSet.HEADLIGHT if lens > 0 else PartSet.HIGH_BEAM,
			Vector2(d, lerpf(bottom, top, 0.52)), 0.033, 0.012
		)
	var inner_low: float = low.call(from + 0.04)
	var outer_low: float = low.call(to - 0.05)
	var outer_high: float = high.call(to - 0.05)
	half.strip(
		parts.on(PartSet.DAYLIGHT),
		[
			Vector2(from + 0.035, inner_low + 0.055), Vector2(from + 0.035, inner_low + 0.02),
			Vector2(to - 0.045, outer_low + 0.022), Vector2(to - 0.04, outer_high - 0.045),
		], 0.0085, 0.012, Color.WHITE
	)
	var blink_from: float = from + 0.4
	var blink_low: float = high.call(blink_from)
	half.strip(
		parts.on(PartSet.INDICATOR_RIGHT if side > 0.0 else PartSet.INDICATOR_LEFT),
		[Vector2(blink_from, blink_low - 0.03), Vector2(to - 0.075, outer_high - 0.04)], 0.0085, 0.013,
		Color.WHITE
	)
	half.pad(
		parts.on(PartSet.LENS), from + 0.004, to - 0.004, style.lamp_low, style.lamp_high, 0.036, 0.034,
		Color(0.02, 0.022, 0.025, 0.05)
	)
