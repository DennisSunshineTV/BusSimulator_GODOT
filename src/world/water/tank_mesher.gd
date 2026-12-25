class_name TankMesher
extends RefCounted
## Offene Betonbecken einer Kläranlage. Über die großen runden dreht sich eine Räumerbrücke.

const _THICKNESS: float = 0.3
## Höhe der Krone über dem Wasser und des Fundaments darunter.
const _RIM: float = 0.35
const _FOOT: float = 2.6
## Kleinere Becken haben keine Brücke.
const _BRIDGED_RADIUS: float = 6.0
const _STEEL: Color = Color(0.46, 0.48, 0.49)
const _GRATING: Color = Color(0.3, 0.31, 0.32)
const _MOTOR: Color = Color(0.1, 0.22, 0.4)


static func add(target: WaterSurfaces, tank: BasinData) -> void:
	var outward: PackedVector2Array = tank.outward()
	_add_wall(target, tank, outward)
	var surface: PackedVector2Array = []
	for point: Vector2 in tank.outline:
		surface.append(Vector2(point.x - target.origin.x, target.origin.z - point.y))
	target.water.add_polygon(
		surface, Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3.UP * tank.level),
		Color(0.0, 0.0, 1.0)
	)
	target.beds.append_array(Polygons.offset(tank.outline, _THICKNESS + 0.1))
	var middle: Vector2 = tank.bounds.get_center()
	var radius: float = tank.bounds.size.x * 0.5
	if tank.outline.size() >= 20 and radius > _BRIDGED_RADIUS:
		_add_bridge(target, Vector3(middle.x, tank.level, middle.y) - target.origin, radius)


## Innenseite, Krone und Außenseite als umlaufendes Band.
static func _add_wall(target: WaterSurfaces, tank: BasinData, outward: PackedVector2Array) -> void:
	const PROFILE: Array[Vector3] = [
		Vector3(0.0, -0.4, 0.0), Vector3(0.0, _RIM, 0.0), Vector3(0.0, _RIM, 1.0),
		Vector3(_THICKNESS, _RIM, 1.0), Vector3(_THICKNESS, _RIM, 2.0), Vector3(_THICKNESS, -_FOOT, 2.0)
	]
	var builder: SurfaceBuilder = target.walls
	var first: int = builder.vertices.size()
	var travelled: float = 0.0
	var count: int = tank.outline.size()
	var is_round: bool = count >= 20
	for step: int in count:
		var a: Vector2 = tank.outline[step]
		var b: Vector2 = tank.outline[(step + 1) % count]
		var length: float = a.distance_to(b)
		var flat: Vector2 = -(b - a).orthogonal().normalized()
		for end: int in 2:
			var number: int = (step + end) % count
			var out: Vector2 = outward[number]
			var facing: Vector2 = out.normalized() if is_round else flat
			for corner: Vector3 in PROFILE:
				var place: Vector2 = tank.outline[number] + out * corner.x
				var normal: Vector3 = Vector3.UP
				if corner.z != 1.0:
					normal = Vector3(facing.x, 0.0, facing.y) * (-1.0 if corner.z == 0.0 else 1.0)
				builder.add_vertex(
					Vector3(place.x, tank.level + corner.y, place.y) - target.origin, normal,
					Vector2(travelled + length * end, corner.y if corner.z != 1.0 else corner.x)
				)
		travelled += length
		for strip: int in [0, 2, 4] as Array[int]:
			var near: int = first + step * PROFILE.size() * 2 + strip
			var far: int = near + PROFILE.size()
			_add_facing(builder, near, near + 1, far + 1, far)


## Viereck, dessen Vorderseite zur Normalen seines ersten Punkts zeigt.
static func _add_facing(builder: SurfaceBuilder, a: int, b: int, c: int, d: int) -> void:
	var from: Vector3 = builder.vertices[a]
	var normal: Vector3 = (builder.vertices[c] - from).cross(builder.vertices[b] - from)
	if normal.dot(builder.normals[a]) > 0.0:
		builder.add_triangle(a, b, c)
		builder.add_triangle(a, c, d)
	else:
		builder.add_triangle(a, c, b)
		builder.add_triangle(a, d, c)


## Steg vom Mittelpfeiler bis auf die Krone; dort läuft er auf einem angetriebenen Rad.
static func _add_bridge(target: WaterSurfaces, middle: Vector3, radius: float) -> void:
	const HALF_WIDTH: float = 0.5
	const DECK: float = 0.72
	const RAIL: float = 1.05
	const POST_GAP: float = 1.6
	const PILLAR: float = 0.55
	var turn: float = fposmod(hash(Vector2i(Vector2(middle.x, middle.z).round())) * 0.001, TAU)
	var ahead: Vector3 = Vector3(cos(turn), 0.0, sin(turn))
	var side: Vector3 = Vector3(-ahead.z, 0.0, ahead.x)
	var length: float = radius + _THICKNESS
	var steel: SurfaceBuilder = target.fittings
	target.walls.add_tube(
		middle + Vector3.DOWN * 0.4, middle + Vector3.UP * (DECK - 0.06), PILLAR, PILLAR, 18
	)
	var center: Vector3 = middle + ahead * length * 0.5 + Vector3.UP * DECK
	steel.add_box(center, Basis(ahead * length * 0.5, Vector3.UP * 0.025, side * HALF_WIDTH), _GRATING)
	for hand: float in [-1.0, 1.0] as Array[float]:
		var edge: Vector3 = side * hand * HALF_WIDTH
		steel.add_box(
			center + edge + Vector3.DOWN * 0.06, Basis(ahead * length * 0.5, Vector3.UP * 0.13, side * 0.03), _STEEL
		)
		var posts: int = roundi(length / POST_GAP)
		for post: int in posts + 1:
			var foot: Vector3 = middle + ahead * length * post / posts + edge + Vector3.UP * DECK
			steel.add_tube(foot, foot + Vector3.UP * RAIL, 0.022, 0.022, 6, _STEEL)
		for height: float in [RAIL * 0.5, RAIL] as Array[float]:
			var from: Vector3 = middle + edge + Vector3.UP * (DECK + height)
			steel.add_tube(from, from + ahead * length, 0.021, 0.021, 6, _STEEL)
	# Fahrwerk auf der Krone mit Getriebemotor.
	var drive: Vector3 = middle + ahead * (radius + _THICKNESS * 0.5) + Vector3.UP * (_RIM + 0.17)
	for hand: float in [-1.0, 1.0] as Array[float]:
		var hub: Vector3 = drive + side * hand * 0.42
		steel.add_tube(hub - ahead * 0.06, hub + ahead * 0.06, 0.17, 0.17, 14, Color(0.05, 0.05, 0.05))
	steel.add_box(
		drive + ahead * 0.34 + Vector3.UP * 0.42, Basis(ahead * 0.16, Vector3.UP * 0.2, side * 0.2), _MOTOR
	)
