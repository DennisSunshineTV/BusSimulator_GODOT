class_name RoofMesher
extends RefCounted
## Dachaufbauten: Klimaanlage, Lüftungsklappen, Batterien.

const _GREY: Color = Color(0.2, 0.205, 0.21)


static func build(plan: BodyPlan, parts: PartSet) -> void:
	var spec: BusSpec = plan.spec
	var target: SurfaceBuilder = parts.on(PartSet.TRIM)
	var roof: float = plan.shape.roof
	var height: float = spec.height - roof
	var from: float = plan.segment.front + (1.6 if plan.is_first() else 0.5)
	var to: float = plan.segment.back - 0.6
	var color: Color = spec.paint.darkened(0.06)
	var middle: float = (from + to) * 0.5
	if spec.id == BusSpec.Id.COACH:
		_add_unit(target, plan, middle, 3.2, 1.9, height, color)
		_add_hatch(target, plan, middle - 3.4)
		_add_hatch(target, plan, middle + 3.2)
		return
	var unit_length: float = minf(2.6, (to - from) * 0.45)
	_add_unit(target, plan, from + unit_length * 0.5, unit_length, 1.8, height, color)
	if spec.drive == BusSpec.Drive.ELECTRIC:
		# Fahrbatterien über die übrige Dachlänge.
		var start: float = from + unit_length + 0.25
		var count: int = maxi(1, floori((to - start) / 1.3))
		var pitch: float = (to - start) / count
		for pack: int in count:
			_add_unit(
				target, plan, start + pitch * (pack + 0.5), pitch - 0.12, 1.86, height * 0.92, color
			)
	else:
		_add_hatch(target, plan, lerpf(from + unit_length, to, 0.3))
		_add_hatch(target, plan, lerpf(from + unit_length, to, 0.8))


static func _add_unit(
	target: SurfaceBuilder, plan: BodyPlan, station: float, length: float, width: float,
	height: float, color: Color
) -> void:
	var roof: float = plan.shape.roof
	var center: Vector3 = Vector3(0.0, roof + height * 0.5 - 0.03, plan.z(station))
	ShapeKit.rounded_box(
		target, Transform3D(Basis.IDENTITY, center), Vector3(width, height + 0.06, length), 0.09, color, 3
	)
	# Lüftergitter obenauf.
	var fans: int = clampi(floori(length / 0.8), 1, 4)
	for fan: int in fans:
		var at: Vector3 = Vector3(0.0, roof + height, plan.z(station) + (fan - (fans - 1) * 0.5) * 0.72)
		ShapeKit.lathe(
			target, Transform3D(Basis.IDENTITY, at),
			[Vector2(0.0, 0.002), Vector2(0.2, 0.002), Vector2(0.22, 0.016), Vector2(0.25, 0.014), Vector2(0.26, 0.0)],
			24, _GREY
		)
	for side: float in [-1.0, 1.0] as Array[float]:
		for slat: int in 4:
			var place: Vector3 = Vector3(side * width * 0.5, roof + 0.05 + slat * 0.03, center.z)
			target.add_box(
				place, Basis.from_scale(Vector3(0.006, 0.008, length * 0.36)), _GREY
			)


static func _add_hatch(target: SurfaceBuilder, plan: BodyPlan, station: float) -> void:
	ShapeKit.rounded_box(
		target, Transform3D(Basis.IDENTITY, Vector3(0.0, plan.shape.roof + 0.02, plan.z(station))),
		Vector3(0.78, 0.09, 0.78), 0.035, Color(0.62, 0.64, 0.65), 2
	)
