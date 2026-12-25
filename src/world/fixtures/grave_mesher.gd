class_name GraveMesher
extends ThingMesher
## Gräber mit Stein, Einfassung, Bepflanzung und Grablicht.

const _STONES: Array[Color] = [
	Color(0.13, 0.13, 0.14), Color(0.42, 0.42, 0.42), Color(0.36, 0.2, 0.17), Color(0.6, 0.57, 0.5)
]
const _FLOWERS: Array[Color] = [
	Color(0.72, 0.12, 0.16), Color(0.82, 0.62, 0.68), Color(0.86, 0.72, 0.2), Color(0.5, 0.25, 0.55),
	Color(0.88, 0.87, 0.82)
]
const _LEAVES: Color = Color(0.17, 0.27, 0.11)
const _SOIL: Color = Color(0.24, 0.18, 0.13)


func add(kind: Fixture.Kind, look: int) -> void:
	match kind:
		Fixture.Kind.GRAVE:
			_add_bed(0.45, _STONES[look])
			_add_stone(0.32, 0.85, look)
		Fixture.Kind.WIDE_GRAVE:
			_add_bed(0.95, _STONES[look])
			_add_stone(0.62, 0.92, look)
		Fixture.Kind.OLD_GRAVE:
			_add_old(look)


## Einfassung mit Erde, Polsterpflanzen und Blumen. [param half] ist die halbe Breite.
func _add_bed(half: float, stone: Color) -> void:
	const LENGTH: float = 0.95
	const KERB: float = 0.045
	for side: float in [-1.0, 1.0] as Array[float]:
		box(Vector3(side * half, 0.0, 0.0), Vector3(KERB, 0.13, LENGTH), stone * 1.1)
		box(Vector3(0.0, 0.0, side * LENGTH), Vector3(half + KERB, 0.13, KERB), stone * 1.1)
	canvas.solid.add_quad(
		Vector3(-half, 0.09, -LENGTH), Vector3(half, 0.09, -LENGTH), Vector3(half, 0.09, LENGTH),
		Vector3(-half, 0.09, LENGTH), Rect2(0.0, 0.0, half * 2.0, LENGTH * 2.0), _SOIL
	)
	canvas.finish(BuildingStyle.Layer.PLASTER, 0.4)
	var plants: int = roundi(half * 11.0)
	for plant: int in plants:
		var place: Vector3 = Vector3(
			random.randf_range(-half + 0.14, half - 0.14), 0.08, random.randf_range(-0.5, LENGTH - 0.16)
		)
		var size: float = random.randf_range(0.1, 0.19)
		dome(place, Vector3(size, size * 0.8, size), _LEAVES * random.randf_range(0.8, 1.4), 6)
		if random.randf() < 0.65:
			dome(
				place + Vector3.UP * size * 0.45, Vector3(size * 0.75, size * 0.55, size * 0.75),
				_FLOWERS[random.randi() % _FLOWERS.size()], 6
			)
	var light: Vector3 = Vector3(half * 0.55, 0.08, 0.66)
	cone(light, 0.14, 0.045, 0.05, Color(0.62, 0.06, 0.05), 8)
	cone(light + Vector3.UP * 0.14, 0.05, 0.055, 0.02, Color(0.5, 0.4, 0.2), 8)


func _add_stone(half: float, height: float, look: int) -> void:
	const DEPTH: float = 0.075
	const BACK: float = -0.82
	var stone: Color = _STONES[look]
	at = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.1, BACK))
	box(Vector3(0.0, 0.02, 0.0), Vector3(half + 0.08, 0.06, 0.13), stone * 1.05)
	match look:
		0:
			box(Vector3(0.0, height * 0.5 + 0.08, 0.0), Vector3(half, height * 0.5, DEPTH), stone)
		1, 2:
			_add_arch(half, height * (0.72 if look == 1 else 0.86), height * 0.24, DEPTH, stone)
		_:
			block(
				Vector3(0.0, height * 0.42 + 0.08, 0.0), Vector3(half * 0.92, height * 0.42, 0.13), stone,
				BuildingStyle.Layer.CONCRETE
			)
	var ink: Color = Color(0.68, 0.6, 0.42) if look != 3 else Color(0.16, 0.15, 0.14)
	var face: float = DEPTH + 0.002 if look != 3 else 0.132
	for line: int in 4:
		panel(
			Vector2(half * random.randf_range(0.7, 1.35), 0.03 if line % 2 == 0 else 0.018),
			Vector3(0.0, height * 0.7 - line * 0.085, face), Vector3.BACK, ink
		)
	at = Transform3D.IDENTITY


## Stein mit gerundeter Oberkante.
func _add_arch(half: float, shoulder: float, rise: float, depth: float, stone: Color) -> void:
	var steps: int = 3 if canvas.is_coarse else 8
	var shape: PackedVector2Array = [Vector2(-half, 0.06)]
	for step: int in steps + 1:
		var angle: float = PI - PI * step / steps
		shape.append(Vector2(cos(angle) * half, shoulder + sin(angle) * rise))
	shape.append(Vector2(half, 0.06))
	for side: float in [-1.0, 1.0] as Array[float]:
		plate(shape, Vector3(0.0, 0.0, side * depth), Vector3(0.0, 0.0, side), stone)
	for corner: int in range(1, shape.size()):
		var a: Vector2 = shape[corner - 1]
		var b: Vector2 = shape[corner]
		canvas.paint.add_quad(
			at * Vector3(a.x, a.y, -depth), at * Vector3(b.x, b.y, -depth), at * Vector3(b.x, b.y, depth),
			at * Vector3(a.x, a.y, depth), Rect2(0, 0, 1, 1), stone * 0.95
		)


## Alte Grabsteine ohne Beet: Stelen und Kreuze, leicht geneigt.
func _add_old(look: int) -> void:
	var stone: Color = _STONES[[1, 3, 1, 3][look]] * 0.85
	const LAYER: BuildingStyle.Layer = BuildingStyle.Layer.CONCRETE
	at = Transform3D(
		Basis(Vector3.RIGHT, random.randf_range(-0.06, 0.06)).rotated(Vector3.BACK, random.randf_range(-0.04, 0.04)),
		Vector3.ZERO
	)
	block(Vector3(0.0, 0.05, 0.0), Vector3(0.38, 0.16, 0.2), stone * 0.9, LAYER)
	if look < 2:
		block(Vector3(0.0, 0.7, 0.0), Vector3(0.29, 0.5, 0.09), stone, LAYER)
		block(Vector3(0.0, 1.22, 0.0), Vector3(0.34, 0.04, 0.12), stone * 0.95, LAYER)
		for line: int in 6:
			panel(
				Vector2(random.randf_range(0.24, 0.42), 0.018), Vector3(0.0, 1.02 - line * 0.09, 0.093),
				Vector3.BACK, stone * 0.55
			)
	else:
		block(Vector3(0.0, 0.8, 0.0), Vector3(0.085, 0.62, 0.075), stone, LAYER)
		block(Vector3(0.0, 1.02, 0.0), Vector3(0.28, 0.085, 0.075), stone, LAYER)
	# Efeu und Gras am Fuß.
	for tuft: int in 7:
		var place: Vector3 = Vector3(random.randf_range(-0.42, 0.42), -0.03, random.randf_range(0.16, 0.36))
		var size: float = random.randf_range(0.05, 0.11)
		dome(place, Vector3(size * 1.4, size, size), _LEAVES * random.randf_range(0.6, 1.2), 5)
