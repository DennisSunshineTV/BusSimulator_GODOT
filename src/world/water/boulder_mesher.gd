class_name BoulderMesher
extends RefCounted
## Kiesel und Blöcke am Ufer und im flachen Wasser.


static func add(builder: SurfaceBuilder, at: Vector3, size: float, random: RandomNumberGenerator) -> void:
	const SEGMENTS: int = 7
	const RINGS: Array[Vector2] = [Vector2(0.86, -0.35), Vector2(1.0, 0.12), Vector2(0.62, 0.52)]
	var turn: Basis = Basis(Vector3.UP, random.randf() * TAU) * Basis.from_scale(
		Vector3(random.randf_range(1.0, 1.5), random.randf_range(0.55, 0.95), random.randf_range(0.75, 1.1)) * size
	)
	var tone: float = random.randf_range(0.62, 1.0)
	var color: Color = Color(tone, tone * random.randf_range(0.93, 1.0), tone * random.randf_range(0.84, 1.0))
	var first: int = builder.vertices.size()
	for ring: Vector2 in RINGS:
		for number: int in SEGMENTS:
			var angle: float = TAU * (number + random.randf_range(-0.25, 0.25)) / SEGMENTS
			var shape: Vector3 = Vector3(cos(angle), 0.0, sin(angle)) * ring.x * random.randf_range(0.85, 1.12)
			shape.y = ring.y * random.randf_range(0.85, 1.15)
			var corner: Vector3 = turn * shape
			builder.add_vertex(at + corner, (corner + Vector3.UP * size * 0.2).normalized(), Vector2.ZERO, color)
	var top: int = builder.add_vertex(at + turn * Vector3(0.05, 0.66, 0.0), Vector3.UP, Vector2.ZERO, color)
	for ring: int in RINGS.size() - 1:
		for number: int in SEGMENTS:
			var next: int = (number + 1) % SEGMENTS
			var low: int = first + ring * SEGMENTS
			builder.add_triangle(low + number, low + next, low + SEGMENTS + next)
			builder.add_triangle(low + number, low + SEGMENTS + next, low + SEGMENTS + number)
	var last: int = first + (RINGS.size() - 1) * SEGMENTS
	for number: int in SEGMENTS:
		builder.add_triangle(last + number, last + (number + 1) % SEGMENTS, top)
