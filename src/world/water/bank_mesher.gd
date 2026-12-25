class_name BankMesher
extends RefCounted
## Böschungen zwischen Uferlinie und Gelände, gemeinsam für Bäche und Teiche.


## Querschnitt an einer Stelle der Uferlinie.
class Shore:
	extends RefCounted
	## Auf dem Wasserspiegel.
	var edge: Vector3
	## Vom Wasser weg.
	var outward: Vector3
	## Höhe der Böschung im Verhältnis zur üblichen.
	var rise: float = 1.0


## Uferprofil: Abstand von der Uferlinie, Höhe über dem Wasser, Kiesanteil. Dahinter folgt Gras.
const _PROFILE: Array[Vector3] = [
	Vector3(-0.14, -0.1, 1.0), Vector3(0.26, 0.07, 0.95), Vector3(0.75, 0.42, 0.25),
	Vector3(2.3, 0.0, 0.0), Vector3(4.6, 0.0, 0.0),
]
## Ab diesem Profilpunkt führt das Ufer allmählich auf Geländehöhe.
const _FIRST_SLOPE: int = 3

var _world: WorldData
var _channels: WaterChannels
var _target: WaterSurfaces


func _init(world: WorldData, channels: WaterChannels, target: WaterSurfaces) -> void:
	_world = world
	_channels = channels
	_target = target


## Böschung zwischen zwei Querschnitten am Ufer von [param own].
func add(own: Resource, a: Shore, b: Shore) -> void:
	const DAMP: float = 0.85
	var builder: SurfaceBuilder = _target.banks
	var first: int = builder.vertices.size()
	for shore: Shore in [a, b] as Array[Shore]:
		var row: PackedVector3Array = []
		var gravel: PackedFloat32Array = []
		for number: int in _PROFILE.size():
			var profile: Vector3 = _PROFILE[number]
			var at: Vector3 = shore.edge + shore.outward * profile.x
			var ground: float = _world.surface_height_at(Vector2(at.x, at.z))
			at.y += profile.y * (shore.rise if number >= 2 else 1.0)
			if number >= _FIRST_SLOPE:
				var brink: float = row[_FIRST_SLOPE - 1].y
				at.y = lerpf(brink, ground, (profile.x - 0.75) / (_PROFILE[-1].x - 0.75))
			if number > 0:
				at.y = maxf(at.y, ground + 0.015)
			var channel: Vector2 = _channels.nearest(own, at)
			if channel.x < 0.75:
				at.y = minf(at.y, channel.y + lerpf(-0.1, 0.42, smoothstep(-0.1, 0.75, channel.x)))
			row.append(at)
			gravel.append(maxf(profile.z, 1.0 - smoothstep(0.2, 0.8, channel.x)))
		var ahead: Vector3 = Vector3.UP.cross(shore.outward)
		for number: int in row.size():
			var out: Vector3 = row[mini(number + 1, row.size() - 1)] - row[maxi(number - 1, 0)]
			var normal: Vector3 = out.cross(ahead).normalized()
			normal = normal if normal.y > 0.0 else -normal
			var place: Vector2 = Vector2(row[number].x, row[number].z)
			var is_crop: bool = _world.ground_at(place) == WorldTypes.Ground.FIELD_CROP
			builder.add_vertex(
				row[number] - _target.origin, normal, place,
				Color(gravel[number], 1.0 if is_crop else 0.0, 0.0, 1.0 - DAMP * gravel[number])
			)
	var count: int = _PROFILE.size()
	for number: int in count - 1:
		add_facing_up(builder, first + number, first + number + 1, first + count + number, first + count + number + 1)


## Zwei Dreiecke zwischen den Kanten a–b und c–d, immer von oben sichtbar.
static func add_facing_up(builder: SurfaceBuilder, a: int, b: int, c: int, d: int) -> void:
	for corners: Vector3i in [Vector3i(a, b, d), Vector3i(a, d, c)] as Array[Vector3i]:
		var from: Vector3 = builder.vertices[corners.x]
		var across: Vector3 = (builder.vertices[corners.z] - from).cross(builder.vertices[corners.y] - from)
		if across.y > 0.0:
			builder.add_triangle(corners.x, corners.y, corners.z)
		else:
			builder.add_triangle(corners.x, corners.z, corners.y)
