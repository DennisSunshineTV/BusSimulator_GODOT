class_name RadioMast
extends RefCounted
## Mobilfunkmast: schlanker Gittermast oder Betonmast mit Antennen und Technikschrank.

const _STEEL: Color = Color(0.55, 0.57, 0.58)
const _CONCRETE: Color = Color(0.62, 0.62, 0.6)
const _ANTENNA: Color = Color(0.82, 0.83, 0.83)


static func add(target: SurfaceBuilder, foot: Vector3, look: int) -> void:
	var height: float = 28.0 + absi(look) % 12
	var turn: float = (absi(look) % 360) / 360.0 * TAU
	if absi(look) % 3 == 0:
		target.add_tube(foot + Vector3.DOWN * 0.5, foot + Vector3.UP * height, 0.42, 0.2, 14, _CONCRETE)
	else:
		_add_lattice(target, foot, height, turn)
	target.add_tube(foot + Vector3.UP * height, foot + Vector3.UP * (height + 3.0), 0.04, 0.02, 6, _STEEL)
	for ring: int in 2:
		var level: Vector3 = foot + Vector3.UP * (height - 1.4 - ring * 4.2)
		_add_antennas(target, level, turn + ring * 0.5, 2.1 if ring == 0 else 1.5)
	for dish: int in 2:
		var out: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, turn + 1.0 + dish * 2.3)
		var center: Vector3 = foot + Vector3.UP * (height - 8.0 - dish * 1.6) + out * 0.7
		target.add_tube(center - out * 0.5, center, 0.05, 0.05, 6, _STEEL)
		target.add_tube(center, center + out * 0.28, 0.32, 0.32, 14, _ANTENNA)
		target.add_tube(center + out * 0.28, center + out * 0.32, 0.32, 0.01, 14, _ANTENNA)
	var side: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, turn)
	var basis: Basis = Basis(side * 0.95, Vector3.UP * 1.15, side.cross(Vector3.UP) * 0.5)
	target.add_box(foot + side * 3.2 + Vector3.UP * 0.95, basis, Color(0.6, 0.62, 0.58))


static func _add_antennas(target: SurfaceBuilder, level: Vector3, turn: float, length: float) -> void:
	const REACH: float = 0.95
	const SECTORS: int = 3
	for sector: int in SECTORS:
		var out: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, turn + TAU * sector / SECTORS)
		var side: Vector3 = out.cross(Vector3.UP)
		target.add_tube(level, level + out * REACH, 0.035, 0.035, 5, _STEEL)
		for offset: float in [-0.22, 0.22] as Array[float]:
			target.add_box(
				level + out * (REACH + 0.08) + side * offset,
				Basis(side * 0.13, Vector3.UP * length * 0.5, -out * 0.06), _ANTENNA
			)


## Dreieckiger Gittermast mit Kreuzverband.
static func _add_lattice(target: SurfaceBuilder, foot: Vector3, height: float, turn: float) -> void:
	const PANELS: int = 14
	const LEGS: int = 3
	var last: PackedVector3Array = []
	for level: int in PANELS + 1:
		var share: float = level / float(PANELS)
		var ring: PackedVector3Array = []
		for leg: int in LEGS:
			var out: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, turn + TAU * leg / LEGS)
			ring.append(foot + out * lerpf(1.15, 0.42, share) + Vector3.UP * (share * height - 0.3 * (1.0 - share)))
		for leg: int in LEGS:
			var next: int = (leg + 1) % LEGS
			target.add_tube(ring[leg], ring[next], 0.022, 0.022, 3, _STEEL)
			if level > 0:
				target.add_tube(last[leg], ring[leg], 0.06, 0.055, 6, _STEEL)
				target.add_tube(last[leg], ring[next], 0.022, 0.022, 3, _STEEL)
				target.add_tube(last[next], ring[leg], 0.022, 0.022, 3, _STEEL)
		last = ring
