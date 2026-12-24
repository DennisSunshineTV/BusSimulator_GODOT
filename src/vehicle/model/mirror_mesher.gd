class_name MirrorMesher
extends RefCounted
## Außenspiegel mit Haltearmen. Die Spiegelfläche selbst gehört zu [BusMirror].

const SIZE: Vector2 = Vector2(0.24, 0.42)
const INSIDE_SIZE: Vector2 = Vector2(0.31, 0.125)
const _BLACK: Color = Color(0.04, 0.041, 0.045)


## Mitte und Ausrichtung der Spiegelfläche; z zeigt zum Fahrer hin, lokal zum Wagenteil.
static func place(plan: BodyPlan, side: float) -> Transform3D:
	var spec: BusSpec = plan.spec
	var is_coach: bool = spec.id == BusSpec.Id.COACH
	var center: Vector3 = Vector3(side * 1.5, 1.9, plan.z(0.42))
	if is_coach:
		center = Vector3(side * 1.36, 2.45, plan.z(-0.3))
	elif side > 0.0:
		center = Vector3(1.36, 2.02, plan.z(-0.2))
	var eye: Vector3 = spec.driver_eye() - Vector3(0.0, 0.0, plan.middle)
	# Blick entlang der Flanke nach hinten, leicht nach unten und außen.
	var view: Vector3 = Vector3(side * 0.07, -0.085, 1.0).normalized()
	var normal: Vector3 = ((eye - center).normalized() + view).normalized()
	var right: Vector3 = Vector3.UP.cross(normal).normalized()
	return Transform3D(Basis(right, normal.cross(right), normal), center)


## Innenspiegel über dem Einstieg mit Blick durch den Gang.
static func inside_place(plan: BodyPlan) -> Transform3D:
	# Die Frontscheibe des Reisebusses ist oben stärker geneigt.
	var station: float = 0.78 if plan.spec.id == BusSpec.Id.COACH else 0.5
	var center: Vector3 = Vector3(0.1, plan.windscreen_area().end.y - 0.42, plan.z(station))
	var eye: Vector3 = plan.spec.driver_eye() - Vector3(0.0, 0.0, plan.middle)
	var aisle: Vector3 = Vector3(-0.03, -0.12, 1.0).normalized()
	var normal: Vector3 = ((eye - center).normalized() + aisle).normalized()
	var right: Vector3 = Vector3.UP.cross(normal).normalized()
	return Transform3D(Basis(right, normal.cross(right), normal), center)


static func build(plan: BodyPlan, parts: PartSet) -> void:
	var target: SurfaceBuilder = parts.on(PartSet.TRIM)
	for side: float in [-1.0, 1.0] as Array[float]:
		var glass: Transform3D = place(plan, side)
		ShapeKit.rounded_box(
			target, glass * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -0.055)),
			Vector3(SIZE.x + 0.04, SIZE.y + 0.04, 0.1), 0.045, _BLACK, 3
		)
		var head: Vector3 = glass * Vector3(0.0, SIZE.y * 0.5 - 0.02, -0.05)
		var front: BodyPanel = plan.front
		var u: float = front.at_x(side * 1.2)
		var root_height: float = plan.windscreen_area().end.y - 0.06
		var root: Vector3 = front.point(u, root_height, -0.01)
		var elbow: Vector3 = Vector3(head.x, root.y + 0.04, head.z - 0.02)
		var path: PackedVector3Array = [root, root.lerp(elbow, 0.5) + Vector3.UP * 0.03, elbow, head]
		ShapeKit.pipe(target, ShapeKit.rounded_path(path, 0.12, 6), 0.026, 10, _BLACK)
