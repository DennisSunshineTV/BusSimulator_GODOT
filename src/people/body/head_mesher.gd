class_name HeadMesher
extends RefCounted
## Kopf und Hals mit Ohren, Brille und Kopfbedeckung. Augen, Brauen und Lippen malt der Shader.

var _skin: SkinBuilder
var _body: BodyProfile
var _shape: PersonShape
var _size: float
var _center: Vector3
## Kopfoberfläche in Kopfhöhen, siehe [method HeadForm.sample].
var surface: PackedVector3Array


static func build(skin: SkinBuilder, body: BodyProfile) -> HeadMesher:
	var mesher: HeadMesher = HeadMesher.new()
	mesher._skin = skin
	mesher._body = body
	mesher._shape = body.shape
	mesher._size = body.rig.head_size
	mesher._center = body.rig.head_center()
	mesher.surface = HeadForm.create(body.shape, body.neck_radius() / mesher._size).sample()
	mesher._add_head()
	for side: float in [-1.0, 1.0] as Array[float]:
		mesher._add_ear(side)
	if body.shape.has_glasses:
		mesher._add_glasses()
	return mesher


## Von Kopfhöhen in Meter am stehenden Körper.
func to_body(place: Vector3) -> Vector3:
	return _center + Vector3(place.x, place.y, -place.z) * _size


## Folge der Knochen vom Kopf zum Rumpf und die Stelle darin für eine Höhe am Kopf.
static func chain() -> PackedInt32Array:
	return [PersonRig.Bone.HEAD, PersonRig.Bone.NECK, PersonRig.Bone.CHEST]


static func along_chain(y: float) -> float:
	return smoothstep(-0.36, -0.6, y) + smoothstep(-0.66, -0.98, y)


func _add_head() -> void:
	var points: PackedVector3Array = []
	var links: PackedFloat32Array = []
	var shades: PackedFloat32Array = []
	for place: Vector3 in surface:
		points.append(to_body(place))
		links.append(along_chain(place.y))
		# Unter dem Kinn und am Halsansatz fällt weniger Licht ein.
		var under: float = smoothstep(-0.42, -0.52, place.y) * smoothstep(0.32, 0.1, place.z) * smoothstep(-0.95, -0.5, place.y)
		shades.append(1.0 - 0.35 * under)
	_skin.sheet(points, HeadForm.COLUMNS, _shape.skin, SkinBuilder.Matter.HEAD, surface, 0.0, chain(), links, shades)


func _add_ear(side: float) -> void:
	const COLUMNS: int = 21
	# Abstand von der Ohrmitte und Höhe über der Ohrebene: Muschel, Gegenleiste, Rinne, Leiste, Rückseite.
	const PROFILE: PackedVector2Array = [
		Vector2(0.0, -0.034), Vector2(0.28, -0.032), Vector2(0.46, -0.012), Vector2(0.6, 0.01), Vector2(0.72, 0.004),
		Vector2(0.84, 0.0), Vector2(0.94, 0.016), Vector2(1.0, 0.008), Vector2(0.97, -0.01), Vector2(0.7, -0.03), Vector2(0.4, -0.055),
	]
	const SHADES: PackedFloat32Array = [0.42, 0.5, 0.72, 0.95, 0.75, 0.8, 1.0, 1.0, 0.9, 0.7, 0.5]
	var middle: Vector3 = _ear_place(side)
	var up: Vector3 = Vector3(side * 0.1, 0.97, -0.2).normalized()
	var back: Vector3 = Vector3(side * 0.48, 0.1, -0.87).normalized()
	var out: Vector3 = back.cross(up) * side
	out = out if out.x * side > 0.0 else -out
	var points: PackedVector3Array = []
	var places: PackedVector3Array = []
	var shades: PackedFloat32Array = []
	# Beide Ohren zeigen nach außen, deshalb laufen ihre Spalten gegenläufig.
	var flip: float = -side
	for row: int in PROFILE.size():
		for column: int in COLUMNS:
			var turn: float = flip * TAU * column / (COLUMNS - 1)
			var high: float = cos(turn)
			var wide: float = sin(turn)
			# Oben breit, unten das schmale Ohrläppchen; vorn liegt das Ohr am Kopf an.
			var width: float = 0.077 * (1.0 + 0.22 * high) * (1.0 if wide > 0.0 else 0.62)
			var rim: float = PROFILE[row].y * (1.0 if wide > -0.2 else 0.5)
			var place: Vector3 = middle + (
				up * high * 0.132 * (1.0 if high > 0.0 else 0.94) + back * wide * width
			) * PROFILE[row].x + out * rim
			places.append(place)
			points.append(to_body(place))
			shades.append(SHADES[row])
	_skin.sheet(points, COLUMNS, _shape.skin, SkinBuilder.Matter.SKIN, places, 0.0, chain(), [], shades)


func _ear_place(side: float) -> Vector3:
	# Die Spalte seitlich am Kopf auf Augenhöhe.
	var best: Vector3 = Vector3.ZERO
	var closest: float = INF
	for place: Vector3 in surface:
		var away: float = Vector2(place.y + 0.055, place.z + 0.02).length()
		if place.x * side > 0.0 and away < closest:
			closest = away
			best = place
	return best + Vector3(side * 0.028, 0.0, -0.012)


func _add_glasses() -> void:
	const THICKNESS: float = 0.0016
	var eye: Vector3 = HeadForm.EYE
	var frame: Color = Color(0.05, 0.045, 0.045) if _shape.face % 3 > 0 else Color(0.35, 0.34, 0.33)
	var half: Vector2 = Vector2(0.105, 0.075 if _shape.face % 2 == 0 else 0.086)
	var power: float = 3.2 if _shape.face % 2 == 0 else 2.2
	for side: float in [-1.0, 1.0] as Array[float]:
		var loop: PackedVector3Array = []
		for step: int in 21:
			var turn: float = TAU * step / 20.0
			var at: Vector2 = Vector2(
				signf(cos(turn)) * pow(absf(cos(turn)), 2.0 / power) * half.x, signf(sin(turn)) * pow(absf(sin(turn)), 2.0 / power) * half.y
			)
			loop.append(to_body(Vector3(side * (eye.x + 0.006) + at.x, at.y - 0.008, 0.415 - 0.35 * pow(absf(side * (eye.x + 0.006) + at.x), 2.0))))
		_add_wire(loop, THICKNESS, frame, Vector3.FORWARD)
		var temple: PackedVector3Array = [
			to_body(Vector3(side * 0.245, 0.025, 0.39)), to_body(Vector3(side * 0.31, 0.028, 0.3)), to_body(Vector3(side * 0.343, 0.026, 0.05)),
			to_body(Vector3(side * 0.345, 0.0, -0.06)),
		]
		_add_wire(temple, THICKNESS, frame, Vector3.UP)
	_add_wire([
		to_body(Vector3(-0.04, 0.012, 0.418)), to_body(Vector3(0.0, 0.024, 0.428)), to_body(Vector3(0.04, 0.012, 0.418)),
	], THICKNESS, frame, Vector3.UP)


func _add_wire(path: PackedVector3Array, radius: float, color: Color, front: Vector3) -> void:
	var rings: Array[SkinBuilder.Ring] = []
	for index: int in path.size():
		var ahead: Vector3 = path[mini(index + 1, path.size() - 1)] - path[maxi(index - 1, 0)]
		if path[0].is_equal_approx(path[-1]) and (index == 0 or index == path.size() - 1):
			ahead = path[1] - path[-2]
		var ring: SkinBuilder.Ring = SkinBuilder.ring(path[index], radius, radius, radius, PersonRig.Bone.HEAD)
		rings.append(ring.lean(ahead.normalized(), front).with_folds(0.0, 0.0))
	_skin.tube(rings, 6, SkinBuilder.Matter.METAL, color)
