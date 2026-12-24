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
		_add_housing(target, glass)
		var head: Vector3 = glass * Vector3(0.0, SIZE.y * 0.5 - 0.03, -0.06)
		var front: BodyPanel = plan.front
		var u: float = front.at_x(side * 1.2)
		var root_height: float = plan.windscreen_area().end.y - 0.06
		var root: Vector3 = front.point(u, root_height, -0.01)
		var elbow: Vector3 = Vector3(head.x, root.y + 0.02, head.z - 0.01)
		var stations: PackedVector3Array = [
			root, root.lerp(elbow, 0.45) + Vector3.UP * 0.05, elbow + Vector3.UP * 0.015, head.lerp(elbow, 0.45), head,
		]
		var path: PackedVector3Array = []
		for step: int in 25:
			path.append(SurfaceKit.path_at(stations, step / 24.0))
		ShapeKit.pipe(target, path, 0.023, 12, _BLACK)
		SurfaceKit.pebble(
			target, Transform3D(Basis.IDENTITY, root), Vector3(0.1, 0.11, 0.11), 3.0, _BLACK, 18, 10
		)
		SurfaceKit.pebble(
			target, Transform3D(glass.basis, head), Vector3(0.075, 0.1, 0.075), 3.0, _BLACK, 16, 8
		)


## Stromlinienförmige Schale, die den Spiegel mit schmalem Rand einfasst.
static func _add_housing(target: SurfaceBuilder, glass: Transform3D) -> void:
	const DEPTH: float = 0.125
	var half: Vector2 = SIZE * 0.5 + Vector2.ONE * 0.016
	SurfaceKit.grid(
		target, SurfaceKit.steps(36), SurfaceKit.steps(12),
		func(column: float, row: float) -> Vector3:
			var bulge: Vector2 = SurfaceKit.superellipse(row * PI * 0.5, Vector2.ONE, 2.7)
			var spot: Vector2 = SurfaceKit.superellipse(-column * TAU, half * bulge.x, 5.0)
			return glass * Vector3(spot.x, spot.y, 0.006 - bulge.y * DEPTH),
		_BLACK
	)
	# Rand vor dem Glas.
	SurfaceKit.grid(
		target, SurfaceKit.steps(36), SurfaceKit.steps(1),
		func(column: float, row: float) -> Vector3:
			var spot: Vector2 = SurfaceKit.superellipse(column * TAU, half * (1.0 - row * 0.1), 5.0)
			return glass * Vector3(spot.x, spot.y, 0.006 - row * 0.008),
		_BLACK
	)
