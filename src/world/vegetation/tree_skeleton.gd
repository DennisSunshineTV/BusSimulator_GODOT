class_name TreeSkeleton
extends RefCounted
## Gewachsene Verzweigung einer Pflanze: Achsen mit ihrer Dicke und die Stellen, an denen
## beblätterte Zweige sitzen. Gleiche Art und Nummer ergeben immer dasselbe Exemplar.


class Axis:
	extends RefCounted
	var points: PackedVector3Array
	var from_radius: float
	var to_radius: float
	## 0 = Stamm, 1 = Ast, 2 = Zweig.
	var order: int


## Eine Zweigkarte: beginnt an der Achse und zeigt in Richtung [member heading].
class Spray:
	extends RefCounted
	var at: Vector3
	var heading: Vector3
	## Ungefähre Richtung der Kartenoberseite.
	var face: Vector3
	var size: float
	## 0 im Kroneninneren bis 1 an der Oberfläche.
	var light: float
	## Fester Zufallswert, etwa für den Zeitpunkt des Laubfalls.
	var chance: float


const _GOLDEN_ANGLE: float = 2.39996

var axes: Array[Axis] = []
var sprays: Array[Spray] = []

var _species: TreeSpecies
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _center: Vector3
var _extent: Vector3
## Unregelmäßiger Umriss: Ausbuchtungen je Himmelsrichtung.
var _bulge: Vector3


static func grow(species: TreeSpecies, variant: int) -> TreeSkeleton:
	var skeleton: TreeSkeleton = TreeSkeleton.new()
	skeleton._species = species
	skeleton._random.seed = 4100 + species.id * 97 + variant * 13
	var low: float = species.height * species.crown_start
	skeleton._center = Vector3.UP * (low + species.height) * 0.5
	skeleton._extent = Vector3(
		species.crown_radius, (species.height - low) * 0.5, species.crown_radius
	)
	skeleton._bulge = Vector3(
		skeleton._random.randf() * TAU, skeleton._random.randf() * TAU,
		skeleton._random.randf_range(0.1, 0.2)
	)
	match species.habit:
		TreeSpecies.Habit.BROADLEAF:
			skeleton._grow_broadleaf()
		TreeSpecies.Habit.CONIFER:
			skeleton._grow_conifer()
		TreeSpecies.Habit.SHRUB:
			skeleton._grow_shrub()
		TreeSpecies.Habit.COLUMN:
			skeleton._grow_column()
	return skeleton


## Helligkeit innerhalb der Krone: Außen und oben kommt mehr Licht an.
func light_at(point: Vector3) -> float:
	var offset: Vector3 = (point - _center) / _extent
	return clampf(offset.length() * 0.8 + offset.y * 0.25, 0.0, 1.0)


## Richtung von der Kronenmitte nach außen.
func outward_at(point: Vector3) -> Vector3:
	var offset: Vector3 = (point - _center) / _extent
	return offset.normalized() if offset.length() > 0.05 else Vector3.UP


func _direction(low: float = -1.0) -> Vector3:
	return Vector3(
		_random.randf_range(-1.0, 1.0), _random.randf_range(low, 1.0), _random.randf_range(-1.0, 1.0)
	).normalized()


func _add_axis(points: PackedVector3Array, from: float, to: float, order: int) -> void:
	var axis: Axis = Axis.new()
	axis.points = points
	axis.from_radius = from
	axis.to_radius = to
	axis.order = order
	axes.append(axis)


func _add_spray(at: Vector3, heading: Vector3, face: Vector3, size: float) -> void:
	var spray: Spray = Spray.new()
	spray.at = at
	spray.heading = heading.normalized()
	spray.face = face.normalized()
	spray.size = size * _random.randf_range(0.82, 1.18)
	spray.light = light_at(at + spray.heading * spray.size * 0.6)
	spray.chance = _random.randf()
	sprays.append(spray)


static func _on_path(path: PackedVector3Array, share: float) -> Vector3:
	var place: float = clampf(share, 0.0, 0.9999) * (path.size() - 1)
	return path[int(place)].lerp(path[int(place) + 1], fposmod(place, 1.0))


static func _along_path(path: PackedVector3Array, share: float) -> Vector3:
	var index: int = int(clampf(share, 0.0, 0.9999) * (path.size() - 1))
	return (path[index + 1] - path[index]).normalized()


## Abstand bis zur Kronenhülle in Richtung [param heading].
func _room(from: Vector3, heading: Vector3) -> float:
	var origin: Vector3 = (from - _center) / _extent
	var ray: Vector3 = heading / _extent
	var azimuth: float = atan2(heading.z, heading.x)
	var hull: float = 1.0 + _bulge.z * (
		sin(azimuth * 3.0 + _bulge.x) * 0.6 + sin(azimuth * 2.0 + heading.y * 3.0 + _bulge.y) * 0.4
	)
	var a: float = ray.length_squared()
	var b: float = origin.dot(ray)
	var c: float = origin.length_squared() - hull * hull
	var root: float = b * b - a * c
	if root <= 0.0:
		return _species.crown_radius * 0.3
	return maxf((-b + sqrt(root)) / a, _species.crown_radius * 0.22)


func _grow_broadleaf() -> void:
	const TRUNK_STEPS: int = 8
	var top: float = _species.height * lerpf(_species.crown_start + 0.15, 0.95, _species.leader)
	var trunk: PackedVector3Array = [Vector3.ZERO]
	var place: Vector3 = Vector3.ZERO
	var lean: Vector3 = _direction(0.0) * Vector3(1.0, 0.0, 1.0) * 0.04
	for step: int in TRUNK_STEPS:
		lean += Vector3(_random.randf_range(-1.0, 1.0), 0.0, _random.randf_range(-1.0, 1.0)) * 0.03
		place += (Vector3.UP + lean) * top / TRUNK_STEPS
		trunk.append(place)
	_add_axis(
		trunk, _species.trunk_radius, _species.trunk_radius * lerpf(0.5, 0.1, _species.leader), 0
	)
	for number: int in _species.limbs:
		var share: float = (number + _random.randf_range(0.2, 0.8)) / _species.limbs
		var height: float = lerpf(
			_species.crown_start * _species.height, top * 0.985, pow(share, 0.8)
		)
		var azimuth: float = number * _GOLDEN_ANGLE + _random.randf_range(-0.35, 0.35)
		var tilt: float = lerpf(_species.low_angle, _species.high_angle, share)
		tilt += _random.randf_range(-0.14, 0.14)
		var heading: Vector3 = Vector3(sin(tilt) * cos(azimuth), cos(tilt), sin(tilt) * sin(azimuth))
		var start: Vector3 = _on_path(trunk, height / top)
		var length: float = _room(start, heading) * _random.randf_range(0.82, 1.02)
		var strength: float = clampf(length / _species.crown_radius, 0.45, 1.1)
		_grow_limb(start, heading, length, _species.trunk_radius * 0.4 * strength, 1)


func _grow_limb(start: Vector3, heading: Vector3, length: float, radius: float, order: int) -> void:
	var steps: int = 5 if order == 1 else 3
	var path: PackedVector3Array = [start]
	var place: Vector3 = start
	for step: int in steps:
		heading += Vector3.UP * _species.limb_curve / steps + _direction() * 0.12
		heading = heading.normalized()
		place += heading * length / steps
		path.append(place)
	_add_axis(path, radius, radius * 0.25, order)
	if order == 2:
		_leaf_out(path, length)
		return
	var count: int = clampi(roundi(length / _species.branch_spacing), 3, 11)
	var side: float = 1.0 if _random.randf() < 0.5 else -1.0
	for number: int in count:
		var share: float = lerpf(0.2, 0.97, (number + _random.randf_range(0.2, 0.8)) / count)
		side = -side
		var along: Vector3 = _along_path(path, share)
		var across: Vector3 = along.cross(Vector3.UP).normalized()
		var roll: float = _random.randf_range(-0.6, 1.0)
		var out: Vector3 = across * side * cos(roll) + across.cross(along) * sin(roll)
		var angle: float = _random.randf_range(0.6, 1.0)
		_grow_limb(
			_on_path(path, share), along * cos(angle) + out * sin(angle),
			length * 0.44 * (1.15 - 0.62 * share), radius * 0.36, 2
		)
	_leaf_out(path.slice(-2), length / steps)


## Besetzt das äußere Stück einer Achse mit Zweigen.
func _leaf_out(path: PackedVector3Array, length: float) -> void:
	var count: int = maxi(2, roundi(length / _species.spray_spacing))
	for number: int in count:
		var share: float = lerpf(0.32, 1.0, number / (count - 1.0))
		var at: Vector3 = _on_path(path, share)
		var along: Vector3 = _along_path(path, share)
		var heading: Vector3 = along + _direction() * (0.75 if share < 0.99 else 0.25)
		var face: Vector3 = outward_at(at) * 0.55 + Vector3.UP * 0.45 + _direction() * 0.85
		if _species.has_hanging_twigs:
			# Die Karte hängt wie ein Vorhang quer unter dem Ast.
			heading = Vector3.DOWN + along * 0.25 + _direction() * 0.22
			face = along.cross(Vector3.DOWN) + _direction() * 0.5
		else:
			heading += Vector3.DOWN * _species.spray_droop
		_add_spray(at, heading, face, _species.spray_size)


## Quirlweise Äste, unten hängend mit aufwärts gebogener Spitze, oben steil.
func _grow_conifer() -> void:
	var height: float = _species.height
	_add_axis(
		[Vector3.ZERO, Vector3.UP * height * 0.35, Vector3.UP * height * 0.7, Vector3.UP * height * 0.985],
		_species.trunk_radius, 0.012, 0
	)
	var y: float = height * _species.crown_start
	var turn: float = _random.randf() * TAU
	while y < height * 0.985:
		var share: float = inverse_lerp(height * _species.crown_start, height, y)
		var reach: float = _species.crown_radius * pow(1.0 - share, 0.82) + 0.12
		var count: int = 6 if share < 0.75 else 5
		turn += 0.52
		for number: int in count:
			var azimuth: float = turn + TAU * number / count + _random.randf_range(-0.22, 0.22)
			var length: float = reach * _random.randf_range(0.76, 1.1)
			var start: Vector3 = Vector3.UP * (y + _random.randf_range(-0.16, 0.16))
			_grow_bough(start, azimuth, length, lerpf(-0.42, 0.75, pow(share, 1.4)))
		y += lerpf(0.78, 0.36, share)
	_add_spray(Vector3.UP * (height - 1.0), Vector3.UP, _direction(), 0.95)
	_add_spray(Vector3.UP * (height - 0.9), Vector3.UP, _direction(), 0.85)


func _grow_bough(start: Vector3, azimuth: float, length: float, rise: float) -> void:
	var out: Vector3 = Vector3(cos(azimuth), 0.0, sin(azimuth))
	var path: PackedVector3Array = [start]
	var place: Vector3 = start
	for step: int in 3:
		var slope: float = rise + 0.22 * step + _random.randf_range(-0.06, 0.06)
		place += (out + Vector3.UP * slope).normalized() * length / 3.0
		path.append(place)
	if length > 0.9:
		_add_axis(path, 0.012 + length * 0.009, 0.005, 1)
	var size: float = minf(_species.spray_size, length * 0.75 + 0.3)
	var across: Vector3 = Vector3(-out.z, 0.0, out.x)
	var at: float = maxf(length - size * 0.7, 0.0)
	_add_spray(
		_on_path(path, at / length), _along_path(path, 0.9) + Vector3.DOWN * 0.12,
		Vector3.UP + across * _random.randf_range(-0.8, 0.8), size
	)
	# Seitentriebe hängen wie ein Kamm vom Ast herab.
	at -= 0.2
	while at > 0.1:
		var share: float = at / length
		for side: float in [-1.0, 1.0] as Array[float]:
			var heading: Vector3 = (
				_along_path(path, share) * _random.randf_range(0.5, 1.0)
				+ across * side * _random.randf_range(0.5, 1.0)
				+ Vector3.DOWN * _random.randf_range(0.35, 1.0)
			)
			_add_spray(
				_on_path(path, share), heading,
				Vector3.UP * 0.6 + _direction(), size * lerpf(0.78, 0.6, share)
			)
		at -= 0.5


## Mehrere Triebe aus dem Boden, die sich nach außen neigen.
func _grow_shrub() -> void:
	for number: int in _species.limbs:
		var azimuth: float = number * _GOLDEN_ANGLE + _random.randf_range(-0.4, 0.4)
		var tilt: float = lerpf(0.08, 1.0, sqrt((number + 0.5) / _species.limbs))
		var heading: Vector3 = Vector3(sin(tilt) * cos(azimuth), cos(tilt), sin(tilt) * sin(azimuth))
		var start: Vector3 = Vector3(cos(azimuth), 0.0, sin(azimuth)) * _species.crown_radius * 0.12
		var length: float = _room(start, heading) * _random.randf_range(0.8, 1.05)
		var path: PackedVector3Array = [start]
		var place: Vector3 = start
		for step: int in 3:
			heading = (heading + Vector3.UP * 0.12 + _direction() * 0.14).normalized()
			place += heading * length / 3.0
			path.append(place)
		_add_axis(path, _species.trunk_radius, _species.trunk_radius * 0.4, 1)
		var count: int = maxi(4, roundi(length / (_species.spray_size * 0.2)))
		for step: int in count:
			var share: float = lerpf(0.08, 0.95, step / (count - 1.0))
			var out: Vector3 = Vector3.UP * 0.45 + heading * 0.5 + _direction(-0.3) * 0.8
			out += Vector3.DOWN * _species.spray_droop
			_add_spray(
				_on_path(path, share), out, outward_at(_on_path(path, share)) + _direction() * 0.7,
				_species.spray_size
			)


## Schmale Säule, deren Wedel senkrecht nach oben stehen.
func _grow_column() -> void:
	var height: float = _species.height
	_add_axis([Vector3.ZERO, Vector3.UP * height * 0.9], _species.trunk_radius, 0.01, 0)
	var count: int = roundi(height * 62.0)
	for number: int in count:
		var share: float = (number + 0.5) / count
		var azimuth: float = number * _GOLDEN_ANGLE
		var profile: float = pow(minf(share * 7.0, 1.0), 0.5) * pow(1.0 - share, 0.42)
		var out: Vector3 = Vector3(cos(azimuth), 0.0, sin(azimuth))
		var at: Vector3 = Vector3.UP * share * (height - 0.4) + out * _species.crown_radius * profile * 0.8
		var tangent: Vector3 = Vector3(-out.z, 0.0, out.x)
		_add_spray(
			at, Vector3.UP + out * _random.randf_range(0.1, 0.45) + tangent * _random.randf_range(-0.25, 0.25),
			out * 0.8 + tangent * _random.randf_range(-1.0, 1.0), _species.spray_size
		)
