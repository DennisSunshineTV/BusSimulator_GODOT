class_name RoomCollision
extends RefCounted
## Unsichtbare Kollisionsformen eines begehbaren Raums samt Stufen vor seiner Tür.

## Eigene Ebene: Nur wer zu Fuß geht, stößt hier an.
const LAYER: int = 1 << 5
const _LANDING: float = 1.0
const _TREAD: float = 0.3
const _RISER: float = 0.17
const _THICK: float = 0.3
## Breite der Stufen neben der Türöffnung.
const _BESIDE: float = 0.25


static func create(plan: InteriorPlan, canvas: InteriorCanvas) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "RoomCollision"
	body.collision_layer = LAYER
	body.collision_mask = 0
	var walls: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	walls.backface_collision = true
	walls.set_faces(_wall_faces(plan))
	_add(body, walls, Transform3D.IDENTITY)
	# Der Boden endet an den Innenwänden, sonst stünde er draußen als unsichtbarer Sims vor.
	for piece: PackedVector2Array in Geometry2D.decompose_polygon_in_convex(plan.room):
		var floor_shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
		var corners: PackedVector3Array = []
		for corner: Vector2 in piece:
			corners.append_array([RoomShell.lift(corner, 0.0), RoomShell.lift(corner, -_THICK)])
		floor_shape.points = corners
		_add(body, floor_shape, Transform3D.IDENTITY)
	_add_box(body, Vector3(0.0, -_THICK * 0.5, -0.2), Vector3(plan.door.width(), _THICK, 0.4))
	for index: int in canvas.blocks.size():
		var box: BoxShape3D = BoxShape3D.new()
		box.size = canvas.block_sizes[index]
		_add(body, box, canvas.blocks[index])
	_add_steps(body, plan)
	return body


static func _add(body: StaticBody3D, shape: Shape3D, place: Transform3D) -> void:
	var node: CollisionShape3D = CollisionShape3D.new()
	node.shape = shape
	node.transform = place
	body.add_child(node)


static func _add_box(body: StaticBody3D, center: Vector3, size: Vector3) -> void:
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	_add(body, box, Transform3D(Basis(), center))


## Innenwände mit Lücke an der Tür, deren Laibung und je ein Stück Außenwand daneben.
static func _wall_faces(plan: InteriorPlan) -> PackedVector3Array:
	const BESIDE_DOOR: float = 1.6
	var faces: PackedVector3Array = []
	var clear: float = RoomDoor.clear_width(plan) * 0.5
	var direction: Vector2 = (plan.door.to - plan.door.from).normalized()
	var middle: Vector2 = (plan.door.from + plan.door.to) * 0.5
	var out: Vector2 = -plan.inward(plan.door.edge)
	for edge: int in plan.room.size():
		var a: Vector2 = plan.wall_from(edge)
		var b: Vector2 = plan.wall_to(edge)
		if edge != plan.door.edge:
			_add_wall(faces, a, b, plan.height)
			continue
		if (b - a).dot(direction) < 0.0:
			var other: Vector2 = a
			a = b
			b = other
		var inner: Vector2 = middle - out * InteriorPlan.WALL
		_add_wall(faces, a, inner - direction * clear, plan.height)
		_add_wall(faces, inner + direction * clear, b, plan.height)
	for side: float in [-1.0, 1.0] as Array[float]:
		var jamb: Vector2 = middle + direction * clear * side
		_add_wall(faces, jamb - out * InteriorPlan.WALL, jamb, plan.height)
		_add_wall(faces, jamb, jamb + direction * BESIDE_DOOR * side, plan.height)
	return faces


static func _add_wall(faces: PackedVector3Array, a: Vector2, b: Vector2, height: float) -> void:
	const BELOW: float = -1.0
	faces.append_array([
		RoomShell.lift(a, BELOW), RoomShell.lift(b, BELOW), RoomShell.lift(b, height),
		RoomShell.lift(a, BELOW), RoomShell.lift(b, height), RoomShell.lift(a, height),
	])


## Podest und Rampe folgen den sichtbaren Stufen aus [BuildingDetailMesher].
static func _add_steps(body: StaticBody3D, plan: InteriorPlan) -> void:
	const FLAT: float = 0.08
	var half: float = plan.door.width() * 0.5 + _BESIDE
	var drop: float = -plan.threshold
	if drop < FLAT:
		# Eben oder etwas hinab in den Raum.
		_add_ramp(body, Vector3(-half, 0.0, -0.05), Vector3(half, 0.0, -0.05), Vector3(0.0, plan.threshold, InteriorPlan.PIT))
		return
	var count: int = ceili(drop / _RISER)
	var landing: float = plan.landing_depth if plan.steps_go_sideways else _LANDING
	_add_box(body, Vector3(0.0, -_THICK * 0.5, landing * 0.5), Vector3(half * 2.0, _THICK, landing))
	if plan.steps_go_sideways:
		var edge: float = half * plan.steps_side
		var run: float = (count - 1) * _TREAD * plan.steps_side
		_add_ramp(
			body, Vector3(edge, 0.0, landing), Vector3(edge, 0.0, 0.0),
			Vector3(maxf(count - 1, 1.0) * _TREAD * plan.steps_side, -drop, 0.0)
		)
		if count > 3 and landing >= BuildingDetailMesher.RAILED_DEPTH:
			_add_rail(body, Vector3(-edge, 0.0, 0.0), Vector3(-edge, 0.0, landing))
			_add_rail(body, Vector3(-edge, 0.0, landing), Vector3(edge, 0.0, landing))
			_add_rail(body, Vector3(edge, 0.0, landing), Vector3(edge + run, -drop, landing))
	else:
		_add_ramp(
			body, Vector3(-half, 0.0, landing), Vector3(half, 0.0, landing),
			Vector3(0.0, -drop, maxf(count - 1, 1.0) * _TREAD)
		)


## Geländer an einer offenen Treppe.
static func _add_rail(body: StaticBody3D, from: Vector3, to: Vector3) -> void:
	const HEIGHT: float = 0.95
	var side: Vector3 = (to - from).cross(Vector3.UP).normalized() * 0.03
	var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	var corners: PackedVector3Array = []
	for foot: Vector3 in [from - side, from + side, to - side, to + side] as Array[Vector3]:
		corners.append_array([foot, foot + Vector3.UP * HEIGHT])
	shape.points = corners
	_add(body, shape, Transform3D.IDENTITY)


## Schräge von der Kante [param left]–[param right] über den Weg [param way].
static func _add_ramp(body: StaticBody3D, left: Vector3, right: Vector3, way: Vector3) -> void:
	var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	var corners: PackedVector3Array = [left, right, left + way, right + way]
	for corner: Vector3 in corners.duplicate() as PackedVector3Array:
		corners.append(corner + Vector3.DOWN * _THICK)
	shape.points = corners
	_add(body, shape, Transform3D.IDENTITY)
