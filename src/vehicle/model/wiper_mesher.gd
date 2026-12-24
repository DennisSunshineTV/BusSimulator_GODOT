class_name WiperMesher
extends RefCounted
## Zwei Parallelogramm-Wischer. Das Blatt bleibt senkrecht und schmiegt sich an die
## gewölbte Scheibe, deshalb wird jede Stellung als eigenes Mesh vorberechnet.

const STAGES: int = 48
## Drehpunkt: Abstand zur Wagenmitte und Tiefe unter der Scheibenunterkante.
const PIVOT_SIDE: float = 0.62
const PIVOT_DROP: float = 0.05
const ARM: float = 0.84
const HALF_BLADE: float = 0.56
## Armwinkel gegen die Waagerechte in Ruhelage (nach außen) und in der Wagenmitte.
const REST_ANGLE: float = deg_to_rad(53.0)
const END_ANGLE: float = deg_to_rad(129.0)
const _BLACK: Color = Color(0.02, 0.02, 0.022)
const _DARK: Color = Color(0.05, 0.05, 0.055)


static func build(plan: BodyPlan) -> Array[SurfaceBuilder]:
	var result: Array[SurfaceBuilder] = []
	for stage: int in STAGES:
		var target: SurfaceBuilder = SurfaceBuilder.new()
		for side: float in [-1.0, 1.0] as Array[float]:
			_add_wiper(target, plan, side, stage / float(STAGES - 1))
		result.append(target)
	return result


static func _add_wiper(target: SurfaceBuilder, plan: BodyPlan, side: float, share: float) -> void:
	var front: BodyPanel = plan.front
	var sill: float = plan.windscreen_area().position.y
	var angle: float = lerpf(REST_ANGLE, END_ANGLE, share)
	var pivot: Vector2 = Vector2(PIVOT_SIDE, sill - PIVOT_DROP)
	var tip: Vector2 = pivot + Vector2(cos(angle), sin(angle)) * ARM
	# Zwei parallele Lenker halten das Blatt aufrecht.
	for offset: float in [-0.035, 0.035] as Array[float]:
		var arm: PackedVector3Array = []
		for step: int in 7:
			var along: float = step / 6.0
			var place: Vector2 = pivot.lerp(tip, along) + Vector2(offset, 0.0)
			var lift: float = 0.02 + 0.045 * sin(PI * clampf(along * 1.05, 0.0, 1.0))
			arm.append(front.point(front.at_x(side * place.x), place.y, lift))
		ShapeKit.pipe(target, arm, 0.0065, 5, _DARK)
		ShapeKit.pipe(target, [
			front.point(front.at_x(side * (pivot.x + offset)), pivot.y, 0.0),
			front.point(front.at_x(side * (pivot.x + offset)), pivot.y, 0.034),
		], 0.014, 8, _DARK)
	var blade: PackedVector3Array = []
	var spine: PackedVector3Array = []
	for step: int in 11:
		var y: float = tip.y + lerpf(-HALF_BLADE, HALF_BLADE, step / 10.0)
		var u: float = front.at_x(side * tip.x)
		blade.append(front.point(u, y, 0.012))
		spine.append(front.point(u, y, 0.02 + 0.012 * sin(PI * step / 10.0)))
	ShapeKit.pipe(target, blade, 0.0055, 5, _BLACK)
	ShapeKit.pipe(target, spine, 0.0075, 5, _DARK)
