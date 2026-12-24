class_name WheelMesher
extends RefCounted
## Bereifte Räder als Drehkörper; die Achse ist lokal x, außen zeigt nach +x.

const TIRE_WIDTH: float = 0.285
const _RUBBER: Color = Color(0.075, 0.075, 0.078)
const _RIM: Color = Color(0.74, 0.75, 0.76)
const _DARK: Color = Color(0.09, 0.09, 0.095)
const _BOLTS: int = 10


static func build(radius: float, is_twin: bool) -> PartSet:
	var parts: PartSet = PartSet.new()
	_add_tire(parts, radius, 0.0)
	if is_twin:
		_add_tire(parts, radius, -TIRE_WIDTH - 0.045)
	_add_rim(parts, radius, is_twin)
	return parts


## Achse von y nach x gedreht.
static func _axis(offset: float) -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(offset, 0.0, 0.0))


static func _add_tire(parts: PartSet, radius: float, offset: float) -> void:
	var half: float = TIRE_WIDTH * 0.5
	var bead: float = radius * 0.62
	var profile: PackedVector2Array = [
		Vector2(bead, half * 0.78), Vector2(bead + 0.025, half * 0.93),
		Vector2(lerpf(bead, radius, 0.45), half), Vector2(lerpf(bead, radius, 0.72), half * 0.985),
		Vector2(radius - 0.03, half * 0.93), Vector2(radius - 0.01, half * 0.87),
		Vector2(radius, half * 0.76),
	]
	# Vier Längsrillen in der Lauffläche.
	for groove: float in [0.48, 0.16, -0.16, -0.48] as Array[float]:
		var at: float = half * groove
		profile.append_array([
			Vector2(radius, at + 0.007), Vector2(radius - 0.013, at + 0.005),
			Vector2(radius - 0.013, at - 0.005), Vector2(radius, at - 0.007),
		])
	for index: int in range(6, -1, -1):
		profile.append(Vector2(profile[index].x, -profile[index].y))
	ShapeKit.lathe(parts.on(PartSet.RUBBER), _axis(offset), profile, 56, _RUBBER)


static func _add_rim(parts: PartSet, radius: float, is_twin: bool) -> void:
	var steel: SurfaceBuilder = parts.on(PartSet.STEEL)
	var half: float = TIRE_WIDTH * 0.5
	var bead: float = radius * 0.625
	# Vorn wölbt sich die Radschüssel nach außen, bei Zwillingsrädern nach innen.
	var dish: float = -0.075 if is_twin else 0.055
	var profile: PackedVector2Array = [
		Vector2(bead * 0.56, dish), Vector2(bead * 0.7, dish - 0.004),
		Vector2(bead * 0.84, dish * 0.45), Vector2(bead * 0.89, half * 0.4 if not is_twin else 0.02),
		Vector2(bead * 0.93, half * 0.72), Vector2(bead * 1.0, half * 0.8), Vector2(bead * 1.012, half * 0.7),
	]
	ShapeKit.lathe(steel, _axis(0.0), profile, 48, _RIM)
	var hub: PackedVector2Array = [
		Vector2(0.0, dish + 0.06), Vector2(0.05, dish + 0.058), Vector2(0.062, dish + 0.045),
		Vector2(0.075, dish + 0.02), Vector2(0.1, dish + 0.012), Vector2(bead * 0.57, dish),
	]
	ShapeKit.lathe(steel, _axis(0.0), hub, 32, _RIM.darkened(0.25))
	for bolt: int in _BOLTS:
		var angle: float = TAU * bolt / _BOLTS
		var place: Vector3 = Vector3(dish, cos(angle) * bead * 0.63, sin(angle) * bead * 0.63)
		ShapeKit.lathe(
			steel, Transform3D(_axis(0.0).basis, place),
			[Vector2(0.0, 0.03), Vector2(0.011, 0.028), Vector2(0.016, 0.018), Vector2(0.017, 0.0)],
			8, _RIM.lightened(0.1)
		)
		var hole: float = angle + PI / _BOLTS
		if bolt % 2 == 0:
			var spot: Vector3 = Vector3(dish * 0.72 + 0.004, cos(hole) * bead * 0.77, sin(hole) * bead * 0.77)
			ShapeKit.disc(
				parts.on(PartSet.TRIM), Transform3D(Basis(Vector3.UP, PI * 0.5), spot), 0.027, 14, _DARK
			)
	# Rückwand, damit man nicht durch das Rad sieht.
	ShapeKit.disc(
		parts.on(PartSet.TRIM),
		Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-half * 0.6, 0.0, 0.0)), bead, 32, _DARK
	)
