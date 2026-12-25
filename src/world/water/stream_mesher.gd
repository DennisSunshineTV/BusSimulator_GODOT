class_name StreamMesher
extends RefCounted
## Zeichnet Bäche: Wasser mit welliger Uferlinie, Böschungen, Steine und Stirnwände, wo ein Bach
## unter einer Straße verschwindet.


## Querschnitt; [member place] liegt in der Mitte auf dem Wasserspiegel.
class Section:
	extends RefCounted
	var place: Vector3
	var side: Vector3
	## Abstand der Uferlinie nach links und rechts.
	var edges: Vector2
	var along: float
	var slope: float


const _SPACING: float = 2.0
## Breite des üppigen Uferbewuchses.
const _LUSH: float = 1.9

var _world: WorldData
var _channels: WaterChannels
var _target: WaterSurfaces
var _banks: BankMesher


func _init(world: WorldData, channels: WaterChannels, target: WaterSurfaces) -> void:
	_world = world
	_channels = channels
	_target = target
	_banks = BankMesher.new(world, channels, target)


## Zeichnet den Bach zwischen zwei Punkten seiner Linie.
func add(line: LinearFeature, step: int) -> void:
	var length: float = line.points[step].distance_to(line.points[step + 1])
	if length < 0.05:
		return
	var start: float = 0.0
	for number: int in step:
		start += line.points[number].distance_to(line.points[number + 1])
	var parts: int = maxi(1, ceili(length / _SPACING))
	var sides: Array[Vector3] = [_side_at(line, step), _side_at(line, step + 1)]
	var previous: Section = _section(line, step, 0.0, start, sides)
	for part: int in range(1, parts + 1):
		var next: Section = _section(line, step, part / float(parts), start, sides)
		var was_open: bool = _is_open(previous)
		if _channels.is_submerged(previous.place) and _channels.is_submerged(next.place):
			pass
		elif was_open and _is_open(next):
			_add_strip(line, previous, next)
		elif was_open != _is_open(next):
			_add_mouth(line, step, start, sides, Vector2(part - 1, part) / parts, was_open)
		previous = next
	var first: Section = _section(line, step, 0.0, start, sides)
	if step == 0 and line.is_piped_before and _is_open(first):
		_add_portal(first, -Vector3.UP.cross(sides[0]))
	if step == line.points.size() - 2 and line.is_piped_after and _is_open(previous):
		_add_portal(previous, Vector3.UP.cross(sides[1]))


func _section(
	line: LinearFeature, step: int, share: float, start: float, sides: Array[Vector3]
) -> Section:
	var a: Vector3 = line.points[step]
	var b: Vector3 = line.points[step + 1]
	var section: Section = Section.new()
	section.place = a.lerp(b, share)
	section.side = sides[0].lerp(sides[1], share)
	section.along = start + a.distance_to(b) * share
	section.slope = clampf((a.y - b.y) / a.distance_to(b), 0.0, 1.0)
	var at: Vector3 = section.place
	var half: float = clampf(line.width, 0.7, 8.0) * 0.5
	section.edges = Vector2(
		half * (1.0 + 0.26 * sin(at.x * 0.71 + at.z * 0.53) + 0.14 * sin(at.x * 1.7 - at.z * 1.3)),
		half * (1.0 + 0.26 * sin(at.x * 0.57 - at.z * 0.77 + 1.9) + 0.14 * sin(at.x * 1.5 + at.z * 1.6))
	)
	return section


## Querrichtung; an Verbindungen zweier Bäche gemittelt, damit die Ufer aneinander passen.
func _side_at(line: LinearFeature, number: int) -> Vector3:
	const JOINT: float = 0.05
	var last: int = line.points.size() - 1
	var before: Vector3 = line.points[maxi(number - 1, 0)]
	var after: Vector3 = line.points[mini(number + 1, last)]
	for other: LinearFeature in _channels.lines:
		if other == line:
			continue
		if number == 0 and other.points[-1].distance_to(line.points[0]) < JOINT:
			before = other.points[-2]
		elif number == last and other.points[0].distance_to(line.points[last]) < JOINT:
			after = other.points[1]
	var along: Vector3 = after - before
	along.y = 0.0
	return along.cross(Vector3.UP).normalized()


## Unter Straßen und Höfen liegt das Gelände höher als das Wasser.
func _is_open(section: Section) -> bool:
	return _world.surface_height_at(Vector2(section.place.x, section.place.z)) < section.place.y


## Der Bach tritt unter eine Straße oder darunter hervor.
func _add_mouth(
	line: LinearFeature, step: int, start: float, sides: Array[Vector3], shares: Vector2, goes_in: bool
) -> void:
	const HALVINGS: int = 5
	var open: float = shares.x if goes_in else shares.y
	var closed: float = shares.y if goes_in else shares.x
	for _halving: int in HALVINGS:
		var middle: float = (open + closed) * 0.5
		if _is_open(_section(line, step, middle, start, sides)):
			open = middle
		else:
			closed = middle
	var mouth: Section = _section(line, step, open, start, sides)
	var far: Section = _section(line, step, shares.x if goes_in else shares.y, start, sides)
	if goes_in:
		_add_strip(line, far, mouth)
	else:
		_add_strip(line, mouth, far)
	_add_portal(mouth, (1.0 if goes_in else -1.0) * Vector3.UP.cross(mouth.side).normalized())


func _add_strip(line: LinearFeature, a: Section, b: Section) -> void:
	const LOWER: float = 0.012
	var first: int = _target.water.vertices.size()
	for section: Section in [a, b] as Array[Section]:
		var is_inside_other: bool = _channels.nearest(line, section.place).x < 0.0
		var drop: Vector3 = Vector3.DOWN * (LOWER if is_inside_other else 0.0)
		for across: Vector2 in [
			Vector2(-section.edges.x - 0.2, -1.0), Vector2(0.0, 0.0), Vector2(section.edges.y + 0.2, 1.0)
		] as Array[Vector2]:
			var edge: float = section.edges.x if across.x < 0.0 else section.edges.y
			_target.water.add_vertex(
				section.place + section.side * across.x + drop - _target.origin, Vector3.UP,
				Vector2(across.x / edge, section.along),
				Color(1.0, clampf(section.slope * 5.0, 0.0, 1.0), clampf(edge / 4.0, 0.0, 1.0))
			)
	for column: int in 2:
		BankMesher.add_facing_up(
			_target.water, first + column, first + column + 1, first + column + 3, first + column + 4
		)
	for hand: float in [-1.0, 1.0] as Array[float]:
		_banks.add(line, _shore_of(a, hand), _shore_of(b, hand))
		var from: float = a.edges.x if hand < 0.0 else a.edges.y
		var to: float = b.edges.x if hand < 0.0 else b.edges.y
		_target.shores.append(_outline(a, b, hand, Vector2(from, to), Vector2(from, to) + Vector2.ONE * _LUSH))
		_target.beds.append(_outline(a, b, hand, Vector2.ZERO, Vector2(from, to) + Vector2.ONE * 0.12))
	_scatter_stones(line, a)


static func _shore_of(section: Section, hand: float) -> BankMesher.Shore:
	var shore: BankMesher.Shore = BankMesher.Shore.new()
	shore.outward = section.side * hand
	shore.edge = section.place + shore.outward * (section.edges.x if hand < 0.0 else section.edges.y)
	shore.rise = 0.75 + 0.5 * absf(sin(section.along * 0.31 + hand))
	return shore


static func _outline(a: Section, b: Section, hand: float, near: Vector2, far: Vector2) -> PackedVector2Array:
	var result: PackedVector2Array = []
	for place: Vector3 in [
		a.place + a.side * near.x * hand, b.place + b.side * near.y * hand,
		b.place + b.side * far.y * hand, a.place + a.side * far.x * hand
	] as Array[Vector3]:
		result.append(Vector2(place.x, place.z))
	return result


## Kiesel und Blöcke am Ufer und im flachen Wasser.
func _scatter_stones(line: LinearFeature, section: Section) -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = hash(Vector2i((Vector2(section.place.x, section.place.z) * 10.0).round()))
	var most: int = 3 if line.width > 1.0 else 1
	for number: int in random.randi_range(0, most):
		var hand: float = 1.0 if random.randf() < 0.5 else -1.0
		var edge: float = section.edges.x if hand < 0.0 else section.edges.y
		var at: Vector3 = section.place + section.side * hand * (edge + random.randfn(0.02, 0.16))
		at += Vector3.UP.cross(section.side) * random.randf_range(-0.9, 0.9)
		BoulderMesher.add(_target.stones, at - _target.origin, 0.09 + 0.26 * pow(random.randf(), 2.2), random)


## Stirnwand mit Rohr; [param inward] zeigt in den Damm.
func _add_portal(mouth: Section, inward: Vector3) -> void:
	const THICKNESS: float = 0.14
	const CORNERS: int = 18
	const LOW: float = -0.5
	var half: float = maxf(mouth.edges.x, mouth.edges.y)
	var behind: Vector3 = mouth.place + inward * 1.4
	var top: float = clampf(_world.surface_height_at(Vector2(behind.x, behind.z)) - mouth.place.y + 0.2, 0.85, 1.7)
	var radius: float = clampf(half * 0.85, 0.3, minf(top - 0.3, 0.75))
	var right: Vector3 = Vector3.UP.cross(-inward)
	var basis: Basis = Basis(right, Vector3.UP, -inward)
	var middle: Vector3 = mouth.place - _target.origin + inward * THICKNESS
	_target.walls.add_box(
		middle + Vector3.UP * (top + LOW) * 0.5,
		Basis(right * (half + 0.75), Vector3.UP * (top - LOW) * 0.5, -inward * THICKNESS)
	)
	_target.walls.add_box(
		middle + Vector3.UP * (top + 0.05),
		Basis(right * (half + 0.82), Vector3.UP * 0.06, -inward * (THICKNESS + 0.06))
	)
	var center: Vector3 = middle - inward * (THICKNESS + 0.012) + Vector3.UP * radius * 0.45
	var disc: PackedVector2Array = []
	for number: int in CORNERS:
		disc.append(Vector2.from_angle(TAU * number / CORNERS) * radius)
	_target.fittings.add_polygon(disc, Transform3D(basis, center), Color(0.05, 0.05, 0.045))
	for number: int in CORNERS:
		var a: Vector3 = basis * Vector3(disc[number].x, disc[number].y, 0.0) * 1.05
		var b: Vector3 = basis * Vector3(disc[(number + 1) % CORNERS].x, disc[(number + 1) % CORNERS].y, 0.0) * 1.05
		_target.walls.add_tube(center + a, center + b, 0.05, 0.05, 6)
