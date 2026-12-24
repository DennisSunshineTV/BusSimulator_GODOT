class_name RearMesher
extends RefCounted
## Heck des Busses: Leuchtenbänder, Motorklappe, Stoßfänger, Kennzeichen, Linienanzeige.

const PLATE_LIFT: float = 0.012
const _RED_GLASS: Color = Color(0.05, 0.002, 0.003, 0.3)


static func plate_y(spec: BusSpec) -> float:
	return 0.78 if spec.id == BusSpec.Id.COACH else 0.62


static func build(plan: BodyPlan, parts: PartSet) -> void:
	var rear: BodyPanel = plan.rear
	var whole: ReliefMesher = ReliefMesher.new(rear)
	_add_bumper(parts, whole, rear.length * 0.5 - 0.015)
	_add_engine_flap(plan, parts, whole)
	FittingKit.add_plate(parts, whole, plate_y(plan.spec), PLATE_LIFT)
	# Kennzeichenleuchte.
	whole.plate(
		parts.on(PartSet.TRIM), Rect2(-0.1, plate_y(plan.spec) + 0.135, 0.2, 0.03), 0.03, 0.012, FittingKit.BLACK
	)
	for side: float in [-1.0, 1.0] as Array[float]:
		_add_lamps(plan, parts, ReliefMesher.new(rear, side), side)
	var top: float = plan.spec.window_top
	whole.plate(parts.on(PartSet.BRAKE), Rect2(-0.24, top + 0.09, 0.48, 0.022), 0.012, 0.008, Color.WHITE)
	var half: float = rear.length * 0.5
	FittingKit.add_display(parts, rear, Rect2(half - 0.75, top - 0.25, 0.42, 0.19), Rect2(0.0, 0.0, 0.2, 1.0))


static func _add_bumper(parts: PartSet, whole: ReliefMesher, edge: float) -> void:
	whole.pad(
		parts.on(PartSet.PAINT), -edge, edge, [Vector2(0.0, 0.335)],
		[Vector2(-edge, 0.55), Vector2(-0.9, 0.55), Vector2(-0.6, 0.53), Vector2(0.6, 0.53), Vector2(0.9, 0.55), Vector2(edge, 0.55)],
		0.034, 0.03, Color.BLACK
	)
	whole.pad(
		parts.on(PartSet.TRIM), -edge, edge, [Vector2(0.0, 0.302)], [Vector2(0.0, 0.4)], 0.04, 0.024,
		FittingKit.DARK
	)
	for side: float in [-1.0, 1.0] as Array[float]:
		whole.plate(
			parts.on(PartSet.REFLECTOR), Rect2(side * 0.98 - 0.075, 0.43, 0.15, 0.04), 0.04, 0.008,
			Color(0.8, 0.01, 0.01)
		)


## Motorklappe mit Griffmulde; beim Dieselbus mit breitem Lüftungsgitter und Auspuff.
static func _add_engine_flap(plan: BodyPlan, parts: PartSet, whole: ReliefMesher) -> void:
	var is_coach: bool = plan.spec.id == BusSpec.Id.COACH
	var top: float = 1.72 if is_coach else 1.44
	FittingKit.add_seam(parts, plan.rear, Rect2(whole.u(-0.93), 0.575, 1.86, top - 0.575))
	whole.plate(parts.on(PartSet.TRIM), Rect2(-0.09, 0.585, 0.18, 0.022), 0.012, 0.008, FittingKit.BLACK)
	for side: float in [-1.0, 1.0] as Array[float]:
		whole.lathe(
			parts.on(PartSet.STEEL), side * 0.86, 0.64, 0.0,
			[Vector2(0.0, 0.004), Vector2(0.012, 0.004), Vector2(0.015, 0.0)], 12, FittingKit.SATIN
		)
	if plan.spec.drive == BusSpec.Drive.DIESEL:
		FittingKit.add_louvres(parts, whole, Rect2(-0.8, top - 0.42, 1.6, 0.36), 0.004, 0.04)
		var pipe: Transform3D = whole.frame(-0.72, 0.36, 0.0)
		ShapeKit.lathe(
			parts.on(PartSet.CHROME),
			pipe * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, -0.05)),
			[Vector2(0.034, 0.02), Vector2(0.036, 0.118), Vector2(0.043, 0.12), Vector2(0.045, 0.0)], 20,
			Color(0.35, 0.34, 0.33)
		)
	else:
		# Der Elektrobus zeigt eine geschlossene Klappe mit Blitz.
		whole.plate(parts.on(PartSet.GLOSS), Rect2(-0.8, 1.0, 1.6, 0.38), 0.005, 0.01, FittingKit.GLOSS)
		SymbolSheet.add(
			parts.on(PartSet.SYMBOL), whole.frame(0.0, 1.19, 0.008), 0.2, SymbolSheet.Symbol.ELECTRIC,
			Color(0.35, 0.8, 0.45)
		)


## Senkrechtes Leuchtenband an der Wagenecke: umlaufendes Schlusslicht, Bremse, Blinker, Rückfahrlicht.
static func _add_lamps(plan: BodyPlan, parts: PartSet, half: ReliefMesher, side: float) -> void:
	var edge: float = plan.rear.length * 0.5 - 0.035
	var from: float = edge - 0.235
	var low: float = 0.86 if plan.spec.id == BusSpec.Id.COACH else 0.7
	var high: float = low + 0.86
	var area: Rect2 = Rect2(from, low, edge - from, high - low)
	half.plate(parts.on(PartSet.GLOSS), area, 0.012, 0.03, FittingKit.GLOSS)
	var inner: float = from + 0.032
	var outer: float = edge - 0.045
	half.strip(
		parts.on(PartSet.TAIL),
		[
			Vector2(inner, high - 0.12), Vector2(inner, high - 0.035), Vector2(outer, high - 0.035),
			Vector2(outer, low + 0.035), Vector2(inner, low + 0.035), Vector2(inner, low + 0.12),
		], 0.0095, 0.014, Color.WHITE, 0.04
	)
	var column: float = lerpf(inner, outer, 0.46)
	var amber: StringName = PartSet.INDICATOR_RIGHT if side > 0.0 else PartSet.INDICATOR_LEFT
	for row: int in 3:
		var y: float = high - 0.185 - row * 0.062
		half.plate(parts.on(PartSet.BRAKE), Rect2(column - 0.055, y, 0.11, 0.046), 0.022, 0.01, Color.WHITE)
	for row: int in 4:
		var y: float = high - 0.415 - row * 0.05
		half.plate(parts.on(amber), Rect2(column - 0.055, y, 0.11, 0.036), 0.022, 0.009, Color.WHITE)
	half.plate(
		parts.on(PartSet.REVERSE), Rect2(column - 0.055, low + 0.13, 0.11, 0.075), 0.022, 0.012, Color.WHITE
	)
	half.plate(
		parts.on(PartSet.LENS), Rect2(from + 0.004, low + 0.004, edge - from - 0.008, high - low - 0.008), 0.034,
		0.034, _RED_GLASS
	)
