class_name SteeringWheelMesher
extends RefCounted
## Lenkrad mit griffigem Kranz, vier Speichen und Tasten. Die Drehachse ist lokal y.

const RADIUS: float = 0.225
## Neigung der Lenkradebene gegen die Waagerechte.
const _TILT: float = deg_to_rad(27.0)


static func place(plan: BodyPlan) -> Transform3D:
	return Transform3D(
		Basis(Vector3.RIGHT, _TILT),
		Vector3(CabKit.DRIVER_X, plan.spec.driver_floor + 0.74, plan.z(1.08))
	)


static func build() -> PartSet:
	var parts: PartSet = PartSet.new()
	_add_rim(parts)
	_add_hub(parts)
	for degrees: float in [68.0, 112.0, 248.0, 292.0] as Array[float]:
		_add_spoke(parts, deg_to_rad(degrees))
	for side: float in [-1.0, 1.0] as Array[float]:
		_add_keys(parts, side)
	return parts


## Kranz mit ovalem Querschnitt und Daumenmulden.
static func _add_rim(parts: PartSet) -> void:
	SurfaceKit.grid(
		parts.on(PartSet.SOFT), SurfaceKit.steps(14), SurfaceKit.steps(72),
		func(column: float, row: float) -> Vector3:
			var turn: float = row * TAU
			var outward: Vector3 = Vector3(sin(turn), 0.0, cos(turn))
			var thumb: float = 1.0 + 0.16 * exp(-pow(sin(turn) * 3.0 - 2.7, 2.0) * 4.0)
			thumb += 0.16 * exp(-pow(sin(turn) * 3.0 + 2.7, 2.0) * 4.0)
			var round_: Vector2 = Vector2.from_angle(-column * TAU) * Vector2(0.0145, 0.0168) * thumb
			return outward * (RADIUS + round_.x) + Vector3.UP * round_.y,
		CabKit.BLACK
	)


## Nabe mit Prallplatte und Zeichen des Herstellers.
static func _add_hub(parts: PartSet) -> void:
	SurfaceKit.pebble(
		parts.on(PartSet.SOFT), Transform3D(Basis.IDENTITY, Vector3(0.0, -0.032, 0.0)),
		Vector3(0.17, 0.05, 0.135), 3.4, CabKit.PANEL, 32, 12
	)
	ShapeKit.lathe(
		parts.on(PartSet.PLASTIC), Transform3D.IDENTITY,
		[Vector2(0.064, -0.04), Vector2(0.06, -0.075), Vector2(0.05, -0.09), Vector2(0.0, -0.092)], 24,
		CabKit.PANEL
	)
	var flat: Transform3D = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, -0.0062, 0.0))
	SymbolSheet.add(
		parts.on(PartSet.SYMBOL), flat, 0.044, SymbolSheet.Symbol.EMBLEM, Color(0.55, 0.57, 0.6)
	)


static func _add_spoke(parts: PartSet, turn: float) -> void:
	var outward: Vector3 = Vector3(sin(turn), 0.0, cos(turn))
	var across: Vector3 = Vector3.UP.cross(outward)
	SurfaceKit.grid(
		parts.on(PartSet.SOFT), SurfaceKit.steps(12), SurfaceKit.steps(6),
		func(column: float, row: float) -> Vector3:
			var width: float = lerpf(0.026, 0.017, sin(row * PI * 0.5))
			var spot: Vector2 = SurfaceKit.superellipse(column * TAU, Vector2(width, 0.0085), 2.6)
			var height: float = lerpf(-0.03, 0.0, smoothstep(0.0, 1.0, row))
			return outward * lerpf(0.055, RADIUS, row) + across * spot.x + Vector3.UP * (height + spot.y),
		CabKit.PANEL
	)


## Tastenfeld neben der Nabe.
static func _add_keys(parts: PartSet, side: float) -> void:
	var symbols: Array[SymbolSheet.Symbol] = [
		SymbolSheet.Symbol.HANDSET, SymbolSheet.Symbol.MICROPHONE, SymbolSheet.Symbol.RETARDER,
		SymbolSheet.Symbol.HORN,
	]
	var field: Vector3 = Vector3(side * 0.108, -0.018, 0.0)
	SurfaceKit.pebble(
		parts.on(PartSet.SOFT), Transform3D(Basis.IDENTITY, field), Vector3(0.062, 0.02, 0.066), 4.0,
		CabKit.PANEL, 20, 8
	)
	for row: int in 2:
		var key: Vector3 = field + Vector3(0.0, 0.0095, (row - 0.5) * 0.028)
		ShapeKit.rounded_box(
			parts.on(PartSet.PLASTIC), Transform3D(Basis.IDENTITY, key), Vector3(0.044, 0.005, 0.022), 0.002,
			CabKit.KEY
		)
		SymbolSheet.add(
			parts.on(PartSet.SYMBOL_LIT),
			Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), key + Vector3.UP * 0.0031), 0.014,
			symbols[row + (0 if side < 0.0 else 2)]
		)
