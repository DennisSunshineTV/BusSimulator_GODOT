class_name SeatMesher
extends RefCounted
## Fahrgastsitz; Ursprung am Boden unter der Sitzmitte, Blick nach -z.

const _SHELL: Color = Color(0.2, 0.21, 0.23)
const _RAIL: Color = Color(0.92, 0.6, 0.03)
const _STEEL: Color = Color(0.55, 0.56, 0.57)


static func build_city(is_aisle: bool) -> PartSet:
	var parts: PartSet = PartSet.new()
	var shell: SurfaceBuilder = parts.on(PartSet.PLASTIC)
	var tilt: Basis = Basis(Vector3.RIGHT, deg_to_rad(9.0))
	ShapeKit.rounded_box(shell, _at(0.0, 0.42, 0.0), Vector3(0.44, 0.045, 0.45), 0.02, _SHELL)
	ShapeKit.rounded_box(
		shell, Transform3D(tilt, Vector3(0.0, 0.72, 0.245)), Vector3(0.44, 0.64, 0.035), 0.017, _SHELL, 3
	)
	var cover: SurfaceBuilder = parts.on(PartSet.FABRIC)
	ShapeKit.rounded_box(cover, _at(0.0, 0.455, -0.005), Vector3(0.41, 0.05, 0.41), 0.022, Color.WHITE)
	ShapeKit.rounded_box(
		cover, Transform3D(tilt, Vector3(0.0, 0.73, 0.216)), Vector3(0.39, 0.55, 0.045), 0.02, Color.WHITE, 3
	)
	# Kragarm zur Seitenwand beziehungsweise Fuß am Gang.
	parts.on(PartSet.STEEL).add_tube(
		Vector3(0.0, 0.0, 0.05), Vector3(0.0, 0.41, 0.05), 0.022, 0.022, 10, _STEEL
	)
	ShapeKit.rounded_box(parts.on(PartSet.STEEL), _at(0.0, 0.01, 0.05), Vector3(0.16, 0.02, 0.16), 0.008, _STEEL)
	if is_aisle:
		var grip: PackedVector3Array = [
			Vector3(-0.19, 0.99, 0.3), Vector3(-0.19, 1.1, 0.325), Vector3(0.19, 1.1, 0.325),
			Vector3(0.19, 0.99, 0.3),
		]
		ShapeKit.pipe(parts.on(PartSet.RAIL), ShapeKit.rounded_path(grip, 0.06), 0.014, 8, _RAIL)
	return parts


static func build_coach(is_aisle: bool) -> PartSet:
	var parts: PartSet = PartSet.new()
	var shell: SurfaceBuilder = parts.on(PartSet.PLASTIC)
	var cover: SurfaceBuilder = parts.on(PartSet.FABRIC)
	var tilt: Basis = Basis(Vector3.RIGHT, deg_to_rad(14.0))
	ShapeKit.rounded_box(shell, _at(0.0, 0.33, 0.02), Vector3(0.43, 0.08, 0.44), 0.03, _SHELL)
	ShapeKit.rounded_box(cover, _at(0.0, 0.42, -0.01), Vector3(0.44, 0.13, 0.48), 0.05, Color.WHITE, 3)
	ShapeKit.rounded_box(
		shell, Transform3D(tilt, Vector3(0.0, 0.8, 0.31)), Vector3(0.43, 0.78, 0.04), 0.02, _SHELL, 3
	)
	ShapeKit.rounded_box(
		cover, Transform3D(tilt, Vector3(0.0, 0.72, 0.235)), Vector3(0.44, 0.58, 0.1), 0.045, Color.WHITE, 3
	)
	# Seitenwangen und Kopfstütze.
	for side: float in [-1.0, 1.0] as Array[float]:
		ShapeKit.rounded_box(
			cover, Transform3D(tilt, Vector3(side * 0.19, 0.72, 0.195)), Vector3(0.06, 0.5, 0.09), 0.028,
			Color.WHITE
		)
	ShapeKit.rounded_box(
		cover, Transform3D(tilt, Vector3(0.0, 1.12, 0.335)), Vector3(0.34, 0.24, 0.1), 0.045, Color.WHITE, 3
	)
	parts.on(PartSet.STEEL).add_box(
		Vector3(0.0, 0.15, 0.05), Basis.from_scale(Vector3(0.03, 0.15, 0.14)), _STEEL
	)
	if is_aisle:
		for side: float in [-1.0, 1.0] as Array[float]:
			ShapeKit.rounded_box(
				shell, _at(side * 0.232, 0.64, 0.02), Vector3(0.045, 0.045, 0.36), 0.02, _SHELL
			)
	return parts


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))
