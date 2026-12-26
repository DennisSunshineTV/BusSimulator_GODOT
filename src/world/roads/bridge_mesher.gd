class_name BridgeMesher
extends RefCounted
## Überbau, Kappen, Geländer, Widerlager und Pfeiler von Brücken.

## Breite der Kappe und Abstand des Geländers von der Fahrbahn.
const _EDGE: float = 0.8
const _RAILING_GAP: float = 0.62
const _DEPTH: float = 0.95
const _RAILING_HEIGHT: float = 1.05
const _POST_SPACING: float = 2.0
const _PIER_SPACING: float = 18.0
const _WIDEST_PIER_SPACING: float = 45.0

var _world: WorldData
var _index: WorldIndex
var _target: RoadSurfaces


func _init(world: WorldData, index: WorldIndex, target: RoadSurfaces) -> void:
	_world = world
	_index = index
	_target = target


func add(geometry: RoadGeometry, from: int, to: int) -> void:
	var concrete: SurfaceBuilder = _target.parts[RoadSurfaces.Part.CONCRETE]
	# Umlaufendes Kappen- und Unterbauprofil, von rechts innen nach links innen: Seite, Abstand vom
	# Fahrbahnrand und Höhe.
	var profile: PackedVector3Array = [
		Vector3(1.0, 0.0, -0.02), Vector3(1.0, 0.0, 0.16), Vector3(1.0, _EDGE, 0.18),
		Vector3(1.0, _EDGE, -_DEPTH), Vector3(-1.0, _EDGE, -_DEPTH), Vector3(-1.0, _EDGE, 0.18),
		Vector3(-1.0, 0.0, 0.16), Vector3(-1.0, 0.0, -0.02)
	]
	var here: PackedVector3Array = _flatten(geometry, from, profile)
	for step: int in range(from, to):
		var next: PackedVector3Array = _flatten(geometry, step + 1, profile)
		for index: int in profile.size() - 1:
			var a: Vector3 = _on_section(geometry, step, here[index])
			var b: Vector3 = _on_section(geometry, step, here[index + 1])
			concrete.add_quad(
				_on_section(geometry, step + 1, next[index]),
				_on_section(geometry, step + 1, next[index + 1]), b, a,
				Rect2(0.0, geometry.distances[step], a.distance_to(b),
					geometry.distances[step + 1] - geometry.distances[step])
			)
		here = next
	for side: float in [-1.0, 1.0] as Array[float]:
		for step: int in range(from, to):
			if not _is_joined(geometry, step, side) and not _is_joined(geometry, step + 1, side):
				_add_railing(geometry, step, side)
	_add_supports(geometry, from, to)


## Ob neben dem Rand eine andere Fahrbahn auf gleicher Höhe anschließt, etwa eine Auffahrt.
func _is_joined(geometry: RoadGeometry, index: int, side: float) -> bool:
	const BESIDE: float = 0.4
	const LEVEL: float = 1.0
	const END: float = 0.5
	var edge: Vector3 = (
		geometry.points[index] + geometry.sides[index] * side * (geometry.halves[index] + BESIDE)
	)
	if _is_on_junction(edge, LEVEL):
		return true
	var lane: RoadSpot = _index.lane_at(edge, geometry, LEVEL)
	# Die eigene Straße läuft hinter der Brücke oft etwas breiter weiter.
	return lane != null and lane.distance > END and lane.distance < lane.geometry.length() - END


## Wo sich Fahrbahnen auf einer Brücke vereinen, liegt neben dem Rand eine Kreuzungsfläche.
func _is_on_junction(place: Vector3, level: float) -> bool:
	const REACH: int = 1
	var flat: Vector2 = Vector2(place.x, place.z)
	var tile: Vector2i = WorldStreamer.tile_of(flat)
	for x: int in range(-REACH, REACH + 1):
		for y: int in range(-REACH, REACH + 1):
			for junction: RoadJunction in WorldIndex.items(_index.junctions, tile + Vector2i(x, y)):
				if absf(junction.height_at(flat, INF) - place.y) < level:
					return true
	return false


## Querschnitt ohne erhöhte Kappe auf den Seiten, an denen eine Fahrbahn anschließt.
func _flatten(geometry: RoadGeometry, index: int, profile: PackedVector3Array) -> PackedVector3Array:
	const FLAT: float = -0.03
	var result: PackedVector3Array = profile.duplicate()
	for side: float in [-1.0, 1.0] as Array[float]:
		if not _is_joined(geometry, index, side):
			continue
		for corner: int in result.size():
			if result[corner].x == side and result[corner].z > 0.0:
				result[corner].z = FLAT
	return result


## Punkt im Querschnitt: Seite (x), Abstand vom Fahrbahnrand (y) und Höhe (z).
func _on_section(geometry: RoadGeometry, index: int, spot: Vector3) -> Vector3:
	return (
		geometry.points[index] - _target.origin
		+ geometry.sides[index] * spot.x * (geometry.halves[index] + spot.y) + Vector3.UP * spot.z
	)


## Geländer zwischen Punkt [param step] und dem nächsten.
func _add_railing(geometry: RoadGeometry, step: int, side: float) -> void:
	var metal: SurfaceBuilder = _target.parts[RoadSurfaces.Part.METAL]
	for height: float in [0.45, 0.75, _RAILING_HEIGHT] as Array[float]:
		var a: Vector3 = _on_section(geometry, step, Vector3(side, _RAILING_GAP, height))
		var b: Vector3 = _on_section(geometry, step + 1, Vector3(side, _RAILING_GAP, height))
		_add_bar(metal, a, b, 0.035 if height > 1.0 else 0.018)
	var length: float = geometry.distances[step + 1] - geometry.distances[step]
	var next: float = ceilf(geometry.distances[step] / _POST_SPACING) * _POST_SPACING
	while next < geometry.distances[step + 1]:
		var share: float = (next - geometry.distances[step]) / length
		var foot: Vector3 = _on_section(geometry, step, Vector3(side, _RAILING_GAP, 0.1)).lerp(
			_on_section(geometry, step + 1, Vector3(side, _RAILING_GAP, 0.1)), share
		)
		_add_bar(metal, foot, foot + Vector3.UP * (_RAILING_HEIGHT - 0.1), 0.025)
		next += _POST_SPACING


static func _add_bar(target: SurfaceBuilder, a: Vector3, b: Vector3, half_width: float) -> void:
	var direction: Vector3 = b - a
	var axis: Vector3 = direction.normalized()
	var helper: Vector3 = Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var u: Vector3 = axis.cross(helper).normalized() * half_width
	var v: Vector3 = u.cross(axis).normalized() * half_width
	target.add_box((a + b) * 0.5, Basis(u, v, -direction * 0.5))


## Widerlager an beiden Enden und Pfeiler bei längeren Brücken.
func _add_supports(geometry: RoadGeometry, from: int, to: int) -> void:
	var last: int = geometry.points.size() - 1
	if from == 0:
		_add_support(geometry, 0, geometry.halves[0] + _EDGE, 0.5)
	if to == last:
		_add_support(geometry, last, geometry.halves[last] + _EDGE, 0.5)
	if geometry.length() < _PIER_SPACING * 1.8:
		return
	# Hohe Talbrücken haben entsprechend weite Felder.
	var middle: Vector3 = geometry.sample(geometry.length() * 0.5, 0.0)
	var clearance: float = middle.y - _world.height_at(Vector2(middle.x, middle.z))
	var spacing: float = clampf(clearance * 0.9, _PIER_SPACING, _WIDEST_PIER_SPACING)
	var spans: int = maxi(2, roundi(geometry.length() / spacing))
	for pier: int in range(1, spans):
		var at: float = geometry.length() * pier / spans
		for index: int in range(maxi(from, 1), mini(to, last - 1) + 1):
			if (
				geometry.distances[index - 1] < at and at <= geometry.distances[index]
				and not _is_above_road(geometry.points[index], 2.0)
			):
				_add_pier(geometry, index)


## Ob unter [param place] eine Fahrbahn oder ein Weg hindurchführt, mit [param gap] Metern Abstand:
## Dort dürfen weder Pfeiler noch Widerlager stehen.
func _is_above_road(place: Vector3, gap: float) -> bool:
	const LEAST_BELOW: float = 2.0
	var flat: Vector2 = Vector2(place.x, place.z)
	for part: Vector3i in WorldIndex.items(_index.roads, WorldStreamer.tile_of(flat)):
		var other: RoadGeometry = _index.geometries[part.x]
		if other.segment.bridge:
			continue
		for index: int in range(part.y + 1, part.z + 1):
			var a: Vector3 = other.points[index - 1]
			var b: Vector3 = other.points[index]
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
				flat, Vector2(a.x, a.z), Vector2(b.x, b.z)
			)
			var is_below: bool = maxf(a.y, b.y) < place.y - LEAST_BELOW
			if is_below and closest.distance_to(flat) < other.halves[index] + gap:
				return true
	return false


## Widerlager quer unter dem Brückenende, ausgespart, wo darunter ein Weg hindurchführt.
func _add_support(geometry: RoadGeometry, index: int, half_width: float, half_depth: float) -> void:
	const PIECE: float = 0.4
	const GAP: float = 0.5
	var top: Vector3 = geometry.points[index]
	var ground: float = _world.height_at(Vector2(top.x, top.z)) - 1.0
	var upper: float = top.y - _DEPTH + 0.05
	if upper - ground < 0.5:
		return
	var side: Vector3 = geometry.sides[index]
	var forward: Vector3 = side.cross(Vector3.UP)
	var pieces: int = ceili(half_width * 2.0 / PIECE)
	var size: float = half_width * 2.0 / pieces
	var first: int = -1
	for piece: int in pieces + 1:
		var is_free: bool = piece < pieces and not _is_above_road(
			top + side * ((piece + 0.5) * size - half_width), GAP + half_depth
		)
		if is_free and first < 0:
			first = piece
		if is_free or first < 0:
			continue
		var middle: Vector3 = top + side * ((first + piece) * 0.5 * size - half_width)
		_target.parts[RoadSurfaces.Part.CONCRETE].add_box(
			Vector3(middle.x, (upper + ground) * 0.5, middle.z) - _target.origin,
			Basis(
				side * (piece - first) * size * 0.5, Vector3.UP * (upper - ground) * 0.5,
				-forward * half_depth
			)
		)
		first = -1


## Zwei runde Stützen mit einem Querbalken darüber.
func _add_pier(geometry: RoadGeometry, index: int) -> void:
	const BEAM_HEIGHT: float = 0.9
	const RADIUS: float = 0.55
	const SIDES: int = 16
	var top: Vector3 = geometry.points[index]
	var ground: float = _world.height_at(Vector2(top.x, top.z)) - 1.0
	var upper: float = top.y - _DEPTH + 0.05
	if upper - ground < BEAM_HEIGHT + 0.5:
		return
	var side: Vector3 = geometry.sides[index]
	var forward: Vector3 = side.cross(Vector3.UP)
	var half: float = geometry.halves[index]
	var concrete: SurfaceBuilder = _target.parts[RoadSurfaces.Part.CONCRETE]
	concrete.add_box(
		Vector3(top.x, upper - BEAM_HEIGHT * 0.5, top.z) - _target.origin,
		Basis(side * half * 0.92, Vector3.UP * BEAM_HEIGHT * 0.5, -forward * (RADIUS + 0.15))
	)
	for column: float in [-1.0, 1.0] as Array[float]:
		var foot: Vector3 = Vector3(top.x, ground, top.z) + side * column * half * 0.58
		var head: Vector3 = Vector3(foot.x, upper - BEAM_HEIGHT + 0.02, foot.z)
		var first: int = concrete.vertices.size()
		concrete.add_tube(foot - _target.origin, head - _target.origin, RADIUS, RADIUS, SIDES)
		for corner: int in range(first, concrete.vertices.size()):
			concrete.uvs[corner] *= Vector2(TAU * RADIUS, head.y - foot.y)
