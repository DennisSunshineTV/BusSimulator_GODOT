class_name PlayThings
extends ThingMesher
## Spielgeräte und die Ausstattung von Sportplätzen.

const _COLORS: Array[Color] = [
	Color(0.68, 0.1, 0.08), Color(0.08, 0.25, 0.55), Color(0.86, 0.6, 0.05), Color(0.12, 0.42, 0.2)
]
const _FRAME: Color = Color(0.42, 0.45, 0.47)


func add(kind: Fixture.Kind, look: int) -> void:
	match kind:
		Fixture.Kind.SLIDE:
			_add_slide(_COLORS[look], _COLORS[(look + 2) % 4])
		Fixture.Kind.SWING:
			_add_swing(_COLORS[look])
		Fixture.Kind.SEESAW:
			_add_seesaw(_COLORS[look])
		Fixture.Kind.SPRINGER:
			_add_springer(_COLORS[look])
		Fixture.Kind.SANDPIT:
			_add_sandpit()
		Fixture.Kind.CLIMBER:
			_add_climber(_COLORS[look])
		Fixture.Kind.GOAL:
			_add_goal(3.72, 2.5, 1.6)
		Fixture.Kind.SMALL_GOAL:
			_add_goal(2.5, 2.05, 1.1)
		Fixture.Kind.FLOODLIGHT:
			_add_floodlight()
		Fixture.Kind.RAMP:
			_add_ramp()
		Fixture.Kind.SKATE_BOX:
			_add_skate_box(_COLORS[look])
		Fixture.Kind.TENNIS_NET:
			_add_net(12.8, 1.07, 1.0, Color(0.08, 0.1, 0.09))
		Fixture.Kind.VOLLEY_NET:
			_add_net(9.5, 2.43, 1.0, DARK)


## Fallschutz: Sandfläche mit Holzrahmen. [param half] sind die halben Kantenlängen.
func _add_sand(half: Vector2, center: float = 0.0) -> void:
	var middle: Vector3 = Vector3(0.0, 0.0, center)
	for side: float in [-1.0, 1.0] as Array[float]:
		timber(middle + Vector3(0.0, -0.2, side * half.y), Vector3(half.x + 0.07, 0.3, 0.07), 0.75)
		timber(middle + Vector3(side * half.x, -0.2, 0.0), Vector3(0.07, 0.3, half.y - 0.07), 0.75)
	canvas.solid.add_quad(
		middle + Vector3(-half.x, 0.05, -half.y), middle + Vector3(half.x, 0.05, -half.y),
		middle + Vector3(half.x, 0.05, half.y), middle + Vector3(-half.x, 0.05, half.y),
		Rect2(-half, half * 2.0), SAND
	)
	canvas.finish(BuildingStyle.Layer.PLASTER, 0.4)


## Spielturm mit Dach, Leiter und Rutsche nach vorn.
func _add_slide(color: Color, second: Color) -> void:
	const FLOOR: float = 1.45
	_add_sand(Vector2(1.7, 2.6), 0.95)
	for x: float in [-0.58, 0.58] as Array[float]:
		for z: float in [-0.58, 0.58] as Array[float]:
			timber(Vector3(x, 1.3, z), Vector3(0.05, 1.5, 0.05))
		timber(Vector3(x, FLOOR + 0.42, 0.0), Vector3(0.02, 0.32, 0.53), 1.1)
		panel(Vector2(0.7, 0.36), Vector3(x + signf(x) * 0.024, FLOOR + 0.42, 0.0), Vector3(signf(x), 0.0, 0.0), second)
	for plank: int in 6:
		timber(Vector3(0.0, FLOOR, (plank - 2.5) * 0.2), Vector3(0.58, 0.022, 0.094), random.randf_range(0.9, 1.05))
	gable_roof(Vector3(0.0, 2.72, 0.0), Vector3(0.78, 0.55, 0.8), color, BuildingStyle.Layer.WOOD)
	for rung: int in 5:
		tube(Vector3(-0.45, 0.24 + rung * 0.27, -0.72 - (4 - rung) * 0.05), Vector3(0.45, 0.24 + rung * 0.27, -0.72 - (4 - rung) * 0.05), 0.022, _FRAME)
	for side: float in [-0.45, 0.45] as Array[float]:
		beam(Vector3(side, -0.1, -1.0), Vector3(side, FLOOR + 0.1, -0.66), Vector2(0.03, 0.05), WOOD)
	# Rutsche: steiles Stück und flacher Auslauf.
	var line: PackedVector3Array = [
		Vector3(0.0, FLOOR + 0.03, 0.6), Vector3(0.0, FLOOR - 0.1, 0.85), Vector3(0.0, 0.42, 2.25),
		Vector3(0.0, 0.32, 2.75)
	]
	for step: int in line.size() - 1:
		bar(line[step], line[step + 1], Vector2(0.24, 0.012), Color(0.7, 0.71, 0.72))
		for side: float in [-0.25, 0.25] as Array[float]:
			var lift: Vector3 = Vector3(side, 0.075, 0.0)
			bar(line[step] + lift, line[step + 1] + lift, Vector2(0.014, 0.085), color)
	for side: float in [-0.2, 0.2] as Array[float]:
		tube(Vector3(side, -0.2, 2.55), Vector3(side, 0.34, 2.55), 0.022, _FRAME)


func _add_swing(color: Color) -> void:
	const HEIGHT: float = 2.3
	const HALF: float = 1.75
	_add_sand(Vector2(2.4, 2.5))
	tube(Vector3(-HALF, HEIGHT, 0.0), Vector3(HALF, HEIGHT, 0.0), 0.045, color, 8)
	for side: float in [-1.0, 1.0] as Array[float]:
		for leg: float in [-0.85, 0.85] as Array[float]:
			tube(Vector3(side * HALF, HEIGHT, 0.0), Vector3(side * (HALF + 0.12), -0.2, leg), 0.04, color, 8)
		var lean: float = random.randf_range(-0.12, 0.12)
		for chain: float in [-0.22, 0.22] as Array[float]:
			tube(
				Vector3(side * 0.8 + chain, HEIGHT - 0.03, 0.0), Vector3(side * 0.8 + chain, 0.47, lean), 0.009,
				_FRAME, 4
			)
		box(Vector3(side * 0.8, 0.46, lean), Vector3(0.24, 0.018, 0.09), DARK)


func _add_seesaw(color: Color) -> void:
	const TILT: float = 0.15
	timber(Vector3(0.0, 0.2, 0.0), Vector3(0.09, 0.32, 0.12), 0.8)
	at = Transform3D(Basis(Vector3.BACK, TILT), Vector3(0.0, 0.52, 0.0))
	timber(Vector3.ZERO, Vector3(1.65, 0.05, 0.07))
	for side: float in [-1.0, 1.0] as Array[float]:
		box(Vector3(side * 1.42, 0.065, 0.0), Vector3(0.17, 0.018, 0.13), color)
		tube(Vector3(side * 1.12, 0.04, 0.0), Vector3(side * 1.12, 0.32, 0.0), 0.016, _FRAME)
		tube(Vector3(side * 1.12, 0.3, -0.16), Vector3(side * 1.12, 0.3, 0.16), 0.016, _FRAME)
		cone(Vector3(side * 1.5, -0.2, 0.0), 0.15, 0.1, 0.1, DARK, 10)


## Federtier: zwei Platten mit Tierumriss auf einer dicken Feder.
func _add_springer(color: Color) -> void:
	for coil: int in 5:
		tube(Vector3(0.0, 0.03 + coil * 0.075, 0.0), Vector3(0.0, 0.065 + coil * 0.075, 0.0), 0.095, DARK, 10)
	var shape: PackedVector2Array = [
		Vector2(-0.42, 0.42), Vector2(-0.46, 0.72), Vector2(-0.3, 0.66), Vector2(0.1, 0.62),
		Vector2(0.24, 0.98), Vector2(0.44, 1.02), Vector2(0.52, 0.84), Vector2(0.38, 0.78),
		Vector2(0.36, 0.45), Vector2(0.1, 0.36), Vector2(-0.2, 0.36)
	]
	for side: float in [-1.0, 1.0] as Array[float]:
		var turned: PackedVector2Array = []
		for corner: Vector2 in shape:
			turned.append(Vector2(corner.x * side, corner.y))
		plate(turned, Vector3(0.0, 0.0, side * 0.07), Vector3(0.0, 0.0, side), color)
		disc(Vector3(0.36, 0.92, side * 0.073), 0.03, Vector3(0.0, 0.0, side), DARK, 8)
	for corner: int in shape.size():
		var a: Vector2 = shape[corner - 1]
		var b: Vector2 = shape[corner]
		bar(Vector3(a.x, a.y, 0.0), Vector3(b.x, b.y, 0.0), Vector2(0.07, 0.006), color * 0.8)
	box(Vector3(-0.1, 0.66, 0.0), Vector3(0.15, 0.02, 0.12), WOOD)
	tube(Vector3(0.2, 0.84, -0.17), Vector3(0.2, 0.84, 0.17), 0.016, _FRAME)
	tube(Vector3(0.05, 0.48, -0.19), Vector3(0.05, 0.48, 0.19), 0.016, _FRAME)


func _add_sandpit() -> void:
	const HALF: float = 1.9
	for side: float in [-1.0, 1.0] as Array[float]:
		timber(Vector3(0.0, -0.05, side * HALF), Vector3(HALF + 0.1, 0.31, 0.1), random.randf_range(0.85, 1.0))
		timber(Vector3(side * HALF, -0.05, 0.0), Vector3(0.1, 0.31, HALF - 0.1), random.randf_range(0.85, 1.0))
	var cells: int = 2 if canvas.is_coarse else 6
	var points: PackedVector3Array = []
	for row: int in cells + 1:
		for column: int in cells + 1:
			var place: Vector2 = Vector2(column, row) / cells * 2.0 - Vector2.ONE
			var rise: float = random.randf_range(-0.05, 0.05) + 0.1 * maxf(0.0, 1.0 - place.distance_to(Vector2(0.4, -0.3)) * 2.2)
			points.append(Vector3(place.x * (HALF - 0.08), 0.13 + rise, place.y * (HALF - 0.08)))
	for row: int in cells:
		for column: int in cells:
			var corner: int = row * (cells + 1) + column
			canvas.solid.add_quad(
				at * points[corner], at * points[corner + 1], at * points[corner + cells + 2],
				at * points[corner + cells + 1],
				Rect2(points[corner].x, points[corner].z, HALF * 2.0 / cells, HALF * 2.0 / cells), SAND
			)
	canvas.finish(BuildingStyle.Layer.PLASTER, 0.4)
	cone(Vector3(-0.7, 0.14, 0.5), 0.17, 0.07, 0.095, _COLORS[0], 9, false)
	cone(Vector3(-0.35, 0.14, 0.75), 0.13, 0.06, 0.08, _COLORS[2], 9, false)
	bar(Vector3(-0.95, 0.18, 0.75), Vector3(-0.68, 0.2, 0.92), Vector2(0.015, 0.015), _COLORS[1])


## Seilpyramide mit Mittelmast.
func _add_climber(color: Color) -> void:
	const TOP: float = 3.7
	const REACH: float = 2.3
	const SIDES: int = 6
	_add_sand(Vector2(2.8, 2.8))
	tube(Vector3(0.0, -0.2, 0.0), Vector3(0.0, TOP + 0.12, 0.0), 0.055, _FRAME, 8)
	for side: int in SIDES:
		var out: Vector2 = Vector2.from_angle(TAU * side / SIDES) * REACH
		var next: Vector2 = Vector2.from_angle(TAU * (side + 1) / SIDES) * REACH
		var foot: Vector3 = Vector3(out.x, 0.05, out.y)
		tube(foot, Vector3(0.0, TOP, 0.0), 0.014, color, 4)
		box(foot, Vector3(0.09, 0.05, 0.09), DARK)
		for ring: int in 5:
			var share: float = (ring + 1) / 6.5
			var height: float = lerpf(0.05, TOP, share)
			tube(
				Vector3(out.x * (1.0 - share), height, out.y * (1.0 - share)),
				Vector3(next.x * (1.0 - share), height, next.y * (1.0 - share)), 0.011, color, 4
			)
			if ring % 2 == 0:
				tube(
					Vector3(out.x * (1.0 - share), height, out.y * (1.0 - share)), Vector3(0.0, height + 0.2, 0.0),
					0.011, color, 4
				)


## Fußballtor mit Netz, Öffnung nach vorn. [param half] ist die halbe Breite.
func _add_goal(half: float, height: float, deep: float) -> void:
	var shallow: float = deep * 0.5
	var threads: Color = Color(0.86, 0.87, 0.87)
	tube(Vector3(-half, height, 0.0), Vector3(half, height, 0.0), 0.06, WHITE, 10)
	for side: float in [-1.0, 1.0] as Array[float]:
		var x: float = side * half
		tube(Vector3(x, -0.2, 0.0), Vector3(x, height + 0.05, 0.0), 0.06, WHITE, 10)
		tube(Vector3(x, height, 0.0), Vector3(x, height - 0.05, -shallow), 0.025, _FRAME)
		tube(Vector3(x, height - 0.05, -shallow), Vector3(x, 0.0, -deep), 0.025, _FRAME)
		tube(Vector3(x, 0.04, 0.0), Vector3(x, 0.04, -deep), 0.025, _FRAME)
		net(
			Vector3(x, height, 0.0), Vector3(x, height - 0.05, -shallow), Vector3(x, 0.0, -deep),
			Vector3(x, 0.0, 0.0), threads
		)
	net(
		Vector3(-half, height - 0.05, -shallow), Vector3(half, height - 0.05, -shallow),
		Vector3(half, 0.0, -deep), Vector3(-half, 0.0, -deep), threads
	)
	net(
		Vector3(-half, height, 0.0), Vector3(half, height, 0.0), Vector3(half, height - 0.05, -shallow),
		Vector3(-half, height - 0.05, -shallow), threads
	)


func _add_floodlight() -> void:
	const HEIGHT: float = 13.0
	canvas.paint.add_tube(Vector3(0.0, -0.4, 0.0), Vector3(0.0, HEIGHT, 0.0), 0.13, 0.06, 10, _FRAME * 1.2)
	bar(Vector3(-1.1, HEIGHT, 0.0), Vector3(1.1, HEIGHT, 0.0), Vector2(0.04, 0.05), _FRAME)
	for lamp: float in [-0.85, 0.0, 0.85] as Array[float]:
		at = Transform3D(Basis(Vector3.RIGHT, 0.75), Vector3(lamp, HEIGHT + 0.12, 0.2))
		box(Vector3.ZERO, Vector3(0.26, 0.2, 0.1), Color(0.3, 0.31, 0.32))
		panel(Vector2(0.44, 0.32), Vector3(0.0, 0.0, 0.103), Vector3.BACK, Color(0.75, 0.77, 0.78))
	at = Transform3D.IDENTITY


## Quarterpipe aus Holz und Stahl, Auffahrt nach vorn.
func _add_ramp() -> void:
	const HALF: float = 2.4
	const HEIGHT: float = 1.25
	const STEPS: int = 7
	var line: PackedVector2Array = [Vector2(-1.3, HEIGHT)]
	for step: int in STEPS + 1:
		var angle: float = PI * 0.5 * step / STEPS
		line.append(Vector2(-0.5 + sin(angle) * 1.9, 0.01 + HEIGHT * (1.0 - angle / (PI * 0.5)) * cos(angle * 0.6)))
	for step: int in line.size() - 1:
		var a: Vector2 = line[step]
		var b: Vector2 = line[step + 1]
		canvas.solid.add_quad(
			Vector3(-HALF, a.y, a.x), Vector3(HALF, a.y, a.x), Vector3(HALF, b.y, b.x), Vector3(-HALF, b.y, b.x),
			Rect2(0.0, step * 0.4, HALF * 2.0, 0.4), WOOD * 1.25
		)
		for side: float in [-1.0, 1.0] as Array[float]:
			var wall: PackedVector3Array = [
				Vector3(side * HALF, a.y, a.x), Vector3(side * HALF, b.y, b.x), Vector3(side * HALF, -0.2, b.x),
				Vector3(side * HALF, -0.2, a.x)
			]
			if side > 0.0:
				wall.reverse()
			canvas.solid.add_quad(wall[0], wall[1], wall[2], wall[3], Rect2(0, 0, 0.4, 1), WOOD * 0.9)
	canvas.finish(BuildingStyle.Layer.WOOD, 0.2)
	timber(Vector3(0.0, HEIGHT * 0.5 - 0.1, -1.3), Vector3(HALF, HEIGHT * 0.5 + 0.1, 0.02), 0.8)
	tube(Vector3(-HALF, HEIGHT, -0.5), Vector3(HALF, HEIGHT, -0.5), 0.03, STEEL, 8)
	for side: float in [-1.0, 0.0, 1.0] as Array[float]:
		tube(Vector3(side * HALF, 0.0, -1.34), Vector3(side * HALF, HEIGHT + 1.0, -1.34), 0.025, STEEL)
	tube(Vector3(-HALF, HEIGHT + 1.0, -1.34), Vector3(HALF, HEIGHT + 1.0, -1.34), 0.025, STEEL)


func _add_skate_box(color: Color) -> void:
	box(Vector3(0.0, 0.2, 0.0), Vector3(1.6, 0.22, 0.6), Color(0.5, 0.5, 0.5))
	box(Vector3(0.0, 0.43, 0.0), Vector3(1.62, 0.02, 0.62), color)
	for side: float in [-1.4, 1.4] as Array[float]:
		tube(Vector3(side, 0.0, 2.2), Vector3(side, 0.45, 2.2), 0.025, STEEL)
	tube(Vector3(-1.7, 0.45, 2.2), Vector3(1.7, 0.45, 2.2), 0.03, STEEL, 8)


## Netz zwischen zwei Pfosten; [param top] ist die Oberkante, [param drop] die Höhe des Netzes.
func _add_net(width: float, top: float, drop: float, color: Color) -> void:
	var half: float = width * 0.5
	for side: float in [-1.0, 1.0] as Array[float]:
		tube(Vector3(side * half, -0.2, 0.0), Vector3(side * half, top + 0.04, 0.0), 0.045, Color(0.1, 0.26, 0.16), 8)
	const PARTS: int = 6
	for part: int in PARTS:
		var from: float = lerpf(-half, half, part / float(PARTS))
		var to: float = lerpf(-half, half, (part + 1) / float(PARTS))
		# Netze hängen in der Mitte etwas durch.
		var a: float = top - 0.13 * (1.0 - pow(from / half, 2.0))
		var b: float = top - 0.13 * (1.0 - pow(to / half, 2.0))
		net(Vector3(from, a, 0.0), Vector3(to, b, 0.0), Vector3(to, b - drop, 0.0), Vector3(from, a - drop, 0.0), color)
		bar(Vector3(from, a, 0.0), Vector3(to, b, 0.0), Vector2(0.012, 0.035), WHITE)
