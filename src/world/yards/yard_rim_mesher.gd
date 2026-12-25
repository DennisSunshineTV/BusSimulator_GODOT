class_name YardRimMesher
extends RefCounted
## Baut Bordstein und Böschung entlang der freien Kanten eines Hofs.

const _KERB_WIDTH: float = 0.12
const _VERGE_WIDTH: float = 1.3
const _STEP: float = 2.0
## Höfe, auf denen Autos parken, haben einen hohen Bordstein.
const _KERBED: Array[WorldTypes.YardKind] = [
	WorldTypes.YardKind.PARKING, WorldTypes.YardKind.BUSINESS, WorldTypes.YardKind.LOGISTICS
]

var stone: SurfaceBuilder = SurfaceBuilder.new()
var verge: SurfaceBuilder = SurfaceBuilder.new()

var _ground: GroundLevel
var _origin: Vector3
var _area: Rect2


func _init(ground: GroundLevel, area: Rect2) -> void:
	_ground = ground
	_area = area
	_origin = Vector3(area.position.x, 0.0, area.position.y)


## Nur die Böschung eines Hofs in Weltkoordinaten.
static func faces(
	ground: GroundLevel, yard: YardData, area: Rect2
) -> PackedVector3Array:
	var mesher: YardRimMesher = YardRimMesher.new(ground, area)
	mesher.add(yard)
	var result: PackedVector3Array = mesher.verge.faces()
	for index: int in result.size():
		result[index] += mesher._origin
	return result


## Einfassung und Böschung entlang der freien Kanten.
func add(yard: YardData) -> void:
	var kerb: float = 0.1 if yard.kind in _KERBED else 0.015
	if yard.surface in YardMesher.LOOSE:
		kerb = 0.0
	var count: int = yard.edges.size()
	for edge: int in count:
		var from: Vector2 = yard.outline[edge]
		var to: Vector2 = yard.outline[(edge + 1) % count]
		if yard.edges[edge] != YardData.Edge.FREE or not _area.has_point((from + to) * 0.5):
			continue
		_add_rim(from, to, _corner_normal(yard, edge), _corner_normal(yard, edge, true), kerb)


## Querrichtung am Anfang oder Ende einer Kante; an Ecken so geneigt, dass Nachbarn sich treffen.
static func _corner_normal(yard: YardData, edge: int, at_end: bool = false) -> Vector2:
	var count: int = yard.edges.size()
	var own: Vector2 = yard.outward(edge)
	var other: int = (edge + (1 if at_end else count - 1)) % count
	if yard.edges[other] != YardData.Edge.FREE:
		return own
	var neighbour: Vector2 = yard.outward(other)
	return (own + neighbour) / maxf(1.0 + own.dot(neighbour), 0.5)


func _add_rim(from: Vector2, to: Vector2, start: Vector2, end: Vector2, kerb: float) -> void:
	var length: float = from.distance_to(to)
	var steps: int = maxi(1, ceili(length / _STEP))
	var profiles: Array[PackedVector3Array] = []
	for step: int in steps + 1:
		var share: float = step / float(steps)
		profiles.append(_rim_profile(from.lerp(to, share), start.lerp(end, share), kerb))
	for step: int in steps:
		var a: PackedVector3Array = profiles[step]
		var b: PackedVector3Array = profiles[step + 1]
		var run: Rect2 = Rect2(length * step / steps, 0.0, length / steps, 0.0)
		if kerb > 0.0:
			for face: int in 3:
				run.size.y = a[face].distance_to(a[face + 1])
				stone.add_quad(a[face], b[face], b[face + 1], a[face + 1], run)
		var first: int = verge.vertices.size()
		var normal: Vector3 = (a[5] - a[4]).cross(b[4] - a[4]).normalized()
		normal = -normal if normal.y < 0.0 else normal
		for corner: int in 4:
			var side: PackedVector3Array = a if corner in [0, 3] else b
			var point: Vector3 = side[4 if corner < 2 else 5]
			verge.add_vertex(
				point, normal,
				Vector2(point.distance_to(side[4]), run.position.x + (0.0 if corner in [0, 3] else run.size.x)),
				Color(0.0, 1.0, 0.0)
			)
		verge.add_triangle(first, first + 1, first + 2)
		verge.add_triangle(first, first + 2, first + 3)


## Sechs Punkte von der Decke nach außen: Bordstein innen, oben, außen, dann die Böschung.
func _rim_profile(place: Vector2, out: Vector2, kerb: float) -> PackedVector3Array:
	const BELOW_GROUND: float = 0.12
	var level: float = _ground.deck_height_at(place)
	var width: float = _KERB_WIDTH if kerb > 0.0 else 0.0
	var outer: Vector2 = place + out * width
	var foot: Vector2 = place + out * (width + _VERGE_WIDTH)
	var low: float = minf(_ground.height_at(foot), level) - BELOW_GROUND
	var result: PackedVector3Array = []
	for point: Vector3 in [
		Vector3(place.x, level - 0.03, place.y), Vector3(place.x, level + kerb, place.y),
		Vector3(outer.x, level + kerb, outer.y), Vector3(outer.x, level - 0.06, outer.y),
		Vector3(outer.x, level + kerb - 0.03, outer.y), Vector3(foot.x, low, foot.y)
	] as Array[Vector3]:
		result.append(point - _origin)
	return result
