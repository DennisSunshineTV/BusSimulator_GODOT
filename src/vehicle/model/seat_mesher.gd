class_name SeatMesher
extends RefCounted
## Fahrgastsitz; Ursprung am Boden unter der Sitzmitte, Blick nach -z.

const _SHELL: Color = Color(0.2, 0.21, 0.23)
const _RAIL: Color = Color(0.92, 0.6, 0.03)
const _STEEL: Color = Color(0.55, 0.56, 0.57)


static func build_city(is_aisle: bool) -> PartSet:
	var parts: PartSet = PartSet.new()
	var shell: SurfaceBuilder = parts.on(PartSet.PLASTIC)
	var cover: SurfaceBuilder = parts.on(PartSet.FABRIC)
	var tilt: Basis = Basis(Vector3.RIGHT, deg_to_rad(10.0))
	var lying: Basis = Basis(Vector3.RIGHT, PI * 0.5 + 0.07)
	# Schale aus einem Guss: Sitzwanne und Lehne, mit weicher Kehle dazwischen.
	SurfaceKit.pebble(shell, _at(0.0, 0.415, 0.0), Vector3(0.45, 0.06, 0.47), 5.0, _SHELL, 20, 8)
	SurfaceKit.pebble(shell, Transform3D(tilt, Vector3(0.0, 0.73, 0.262)), Vector3(0.45, 0.68, 0.05), 5.0, _SHELL, 20, 10)
	SurfaceKit.pebble(shell, _at(0.0, 0.445, 0.215), Vector3(0.43, 0.1, 0.09), 3.0, _SHELL, 16, 6)
	cushion(cover, Transform3D(lying, Vector3(0.0, 0.452, -0.012)), Vector3(0.42, 0.42, 0.06), 0.012, 0.05)
	cushion(cover, Transform3D(tilt, Vector3(0.0, 0.745, 0.226)), Vector3(0.405, 0.56, 0.055), 0.018, 0.08)
	# Ein Träger von der Seitenwand hält beide Sitze; nur am Gang steht ein Fuß. Unter dem Fensterplatz
	# liegt manchmal das Radhaus.
	var reach: Vector3 = Vector3.RIGHT * (0.225 if is_aisle else 0.265)
	var beam: Vector3 = Vector3(0.0, 0.386, 0.05)
	parts.on(PartSet.STEEL).add_tube(beam - reach, beam + reach, 0.018, 0.018, 10, _STEEL)
	if is_aisle:
		parts.on(PartSet.STEEL).add_tube(
			Vector3(0.0, 0.0, 0.05), Vector3(0.0, 0.4, 0.05), 0.026, 0.022, 12, _STEEL
		)
		ShapeKit.lathe(
			parts.on(PartSet.STEEL), _at(0.0, 0.0, 0.05),
			[Vector2(0.024, 0.03), Vector2(0.032, 0.022), Vector2(0.05, 0.012), Vector2(0.055, 0.0)], 18, _STEEL
		)
		var grip: PackedVector3Array = [
			Vector3(-0.195, 0.95, 0.31), Vector3(-0.195, 1.1, 0.34), Vector3(0.195, 1.1, 0.34),
			Vector3(0.195, 0.95, 0.31),
		]
		ShapeKit.pipe(parts.on(PartSet.RAIL), ShapeKit.rounded_path(grip, 0.07), 0.0145, 10, _RAIL)
	return parts


static func build_coach(is_aisle: bool) -> PartSet:
	var parts: PartSet = PartSet.new()
	var shell: SurfaceBuilder = parts.on(PartSet.PLASTIC)
	var cover: SurfaceBuilder = parts.on(PartSet.FABRIC)
	var tilt: Basis = Basis(Vector3.RIGHT, deg_to_rad(14.0))
	var lying: Basis = Basis(Vector3.RIGHT, PI * 0.5 + 0.09)
	SurfaceKit.pebble(shell, _at(0.0, 0.33, 0.03), Vector3(0.44, 0.1, 0.46), 4.0, _SHELL, 20, 8)
	cushion(cover, Transform3D(lying, Vector3(0.0, 0.415, -0.01)), Vector3(0.45, 0.49, 0.14), 0.03, 0.05)
	SurfaceKit.pebble(shell, Transform3D(tilt, Vector3(0.0, 0.8, 0.325)), Vector3(0.43, 0.8, 0.06), 5.0, _SHELL, 20, 10)
	cushion(cover, Transform3D(tilt, Vector3(0.0, 0.73, 0.235)), Vector3(0.45, 0.62, 0.12), 0.055, 0.1)
	cushion(cover, Transform3D(tilt, Vector3(0.0, 1.125, 0.325)), Vector3(0.36, 0.25, 0.11), 0.035, 0.12)
	parts.on(PartSet.STEEL).add_box(
		Vector3(0.0, 0.15, 0.05), Basis.from_scale(Vector3(0.03, 0.15, 0.14)), _STEEL
	)
	# Netz und Klapptisch auf der Rückseite.
	var back: Transform3D = Transform3D(tilt, Vector3(0.0, 0.86, 0.375))
	ShapeKit.rounded_box(shell, back, Vector3(0.36, 0.2, 0.018), 0.008, Color(0.15, 0.155, 0.17))
	ShapeKit.rounded_box(
		parts.on(PartSet.RUBBER), back.translated_local(Vector3(0.0, -0.28, -0.012)), Vector3(0.34, 0.2, 0.014), 0.006,
		Color(0.05, 0.05, 0.055)
	)
	if is_aisle:
		for side: float in [-1.0, 1.0] as Array[float]:
			SurfaceKit.pebble(
				parts.on(PartSet.SOFT), _at(side * 0.232, 0.64, 0.02), Vector3(0.05, 0.05, 0.38), 4.0, _SHELL, 14, 6
			)
	return parts


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


## Polster in der xy-Ebene von [param place]. Die Vorderseite (-z) ist gemuldet, ihre Wangen stehen
## um [param wing] vor; nach oben wird es um den Anteil [param taper] schmaler.
static func cushion(
	target: SurfaceBuilder, place: Transform3D, size: Vector3, wing: float, taper: float,
	columns: int = 24, rows: int = 10
) -> void:
	var half: Vector3 = size * 0.5
	SurfaceKit.grid(
		target, SurfaceKit.steps(columns), SurfaceKit.steps(rows),
		func(column: float, row: float) -> Vector3:
			var height: Vector2 = SurfaceKit.superellipse((row - 0.5) * PI, Vector2.ONE, 5.0)
			var ring: Vector2 = SurfaceKit.superellipse(column * TAU, Vector2.ONE, 3.6)
			var width: float = half.x * (1.0 - taper * smoothstep(0.1, 1.0, height.y))
			var spot: Vector3 = Vector3(
				ring.x * height.x * width, height.y * half.y, -ring.y * height.x * half.z
			)
			if spot.z < 0.0:
				spot.z -= wing * smoothstep(0.45, 0.95, absf(ring.x)) * height.x
				spot.z += wing * 0.35 * (1.0 - absf(ring.x)) * height.x
			return place * spot,
		Color.WHITE
	)
