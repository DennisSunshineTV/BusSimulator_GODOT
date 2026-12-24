class_name LaneArrows
extends RefCounted
## Richtungspfeile (Zeichen 297) auf den Fahrstreifen vor Kreuzungen.

## Abstand der vordersten Pfeilspitze vom Ende des Fahrstreifens und der Pfeile untereinander.
const _FIRST: float = 5.0
const _SPACING: float = 24.0
const _LENGTH: float = 5.0
## Außerorts sind die Pfeile gestreckter, weil man schneller auf sie zufährt.
const _RURAL_STRETCH: float = 1.5
const _LIFT: float = 0.012
## Längere Kanten werden geteilt, damit der Pfeil der Fahrbahn folgt.
const _LONGEST_EDGE: float = 1.2

## Umrisse mit der Spitze vorn; x nach rechts, y in Fahrtrichtung.
const _THROUGH: PackedVector2Array = [
	Vector2(-0.075, -5.0), Vector2(0.075, -5.0), Vector2(0.075, -1.95), Vector2(0.45, -2.1),
	Vector2(0.0, 0.0), Vector2(-0.45, -2.1), Vector2(-0.075, -1.95)
]
const _RIGHT: PackedVector2Array = [
	Vector2(-0.075, -5.0), Vector2(0.075, -5.0), Vector2(0.075, -2.75), Vector2(0.14, -2.1),
	Vector2(0.36, -1.75), Vector2(0.36, -2.55), Vector2(1.0, -1.35), Vector2(0.36, -0.15),
	Vector2(0.36, -1.0), Vector2(0.06, -1.35), Vector2(-0.06, -2.0), Vector2(-0.075, -2.75)
]
const _THROUGH_RIGHT: PackedVector2Array = [
	Vector2(-0.075, -5.0), Vector2(0.075, -5.0), Vector2(0.075, -3.75), Vector2(0.16, -3.2),
	Vector2(0.36, -2.95), Vector2(0.36, -3.55), Vector2(0.95, -2.55), Vector2(0.36, -1.55),
	Vector2(0.36, -2.25), Vector2(0.075, -2.55), Vector2(0.075, -1.6), Vector2(0.42, -1.75),
	Vector2(0.0, 0.0), Vector2(-0.42, -1.75), Vector2(-0.075, -1.6)
]
const _MERGE_RIGHT: PackedVector2Array = [
	Vector2(-0.55, -5.0), Vector2(-0.4, -5.0), Vector2(-0.4, -3.9), Vector2(-0.3, -3.3),
	Vector2(0.2, -2.0), Vector2(0.48, -2.35), Vector2(0.62, 0.0), Vector2(-0.24, -1.55),
	Vector2(0.06, -1.75), Vector2(-0.44, -3.1), Vector2(-0.55, -3.75)
]

var _site: PropLayer.Site
var _geometry: RoadGeometry


func _init(site: PropLayer.Site, geometry: RoadGeometry) -> void:
	_site = site
	_geometry = geometry


## Alle Pfeile zwischen zwei Punkten der Mittellinie.
func add(from: int, to: int) -> void:
	var segment: RoadSegment = _geometry.segment
	for is_forward: bool in [true, false] as Array[bool]:
		var arrows: PackedByteArray = segment.arrows_forward if is_forward else segment.arrows_backward
		for lane: int in arrows.size():
			var arrow: WorldTypes.Arrow = arrows[lane] as WorldTypes.Arrow
			# Auf Autobahnen stehen Pfeile nur dort, wo ein Fahrstreifen abzweigt oder endet.
			var is_plain: bool = arrow == WorldTypes.Arrow.THROUGH and segment.oneway
			if arrow != WorldTypes.Arrow.NONE and not is_plain:
				_add_row(arrow, lane, is_forward, _geometry.distances[from], _geometry.distances[to])


## Pfeile eines Fahrstreifens, gezählt von seinem Ende.
func _add_row(arrow: WorldTypes.Arrow, lane: int, is_forward: bool, from: float, to: float) -> void:
	var stretch: float = 1.0 if _geometry.segment.in_town else _RURAL_STRETCH
	var before_end: float = _FIRST * stretch
	while before_end + (_LENGTH + _FIRST) * stretch < _geometry.length():
		var tip: float = _geometry.length() - before_end if is_forward else before_end
		if tip >= from and tip < to:
			_add_arrow(arrow, lane, is_forward, tip, stretch)
		before_end += _SPACING * stretch


func _add_arrow(arrow: WorldTypes.Arrow, lane: int, is_forward: bool, tip: float, stretch: float) -> void:
	var shape: PackedVector2Array = _divided(_shape_of(arrow))
	var travel: float = 1.0 if is_forward else -1.0
	var first: int = _site.markings.vertices.size()
	for point: Vector2 in shape:
		var distance: float = tip + point.y * stretch * travel
		var center: float = RoadLanes.centers(
			_geometry.segment, _geometry.half_at(distance), is_forward
		)[lane]
		var place: Vector3 = _geometry.sample(distance, center + point.x * travel)
		_site.markings.add_vertex(
			place + Vector3.UP * _LIFT - _site.origin, Vector3.UP, point, PropLayer.MARKING
		)
	var triangles: PackedInt32Array = Polygons.triangulate(shape)
	for at: int in range(0, triangles.size(), 3):
		var a: int = triangles[at]
		var b: int = triangles[at + 1]
		var c: int = triangles[at + 2]
		# Von oben gesehen zeigt y nach vorn: Ein positives Kreuzprodukt läuft gegen den Uhrzeiger.
		if (shape[b] - shape[a]).cross(shape[c] - shape[a]) > 0.0:
			_site.markings.add_triangle(first + a, first + c, first + b)
		else:
			_site.markings.add_triangle(first + a, first + b, first + c)


static func _shape_of(arrow: WorldTypes.Arrow) -> PackedVector2Array:
	match arrow:
		WorldTypes.Arrow.RIGHT:
			return _RIGHT
		WorldTypes.Arrow.LEFT:
			return _mirrored(_RIGHT)
		WorldTypes.Arrow.THROUGH_RIGHT:
			return _THROUGH_RIGHT
		WorldTypes.Arrow.THROUGH_LEFT:
			return _mirrored(_THROUGH_RIGHT)
		WorldTypes.Arrow.MERGE_RIGHT:
			return _MERGE_RIGHT
		WorldTypes.Arrow.MERGE_LEFT:
			return _mirrored(_MERGE_RIGHT)
	return _THROUGH


static func _mirrored(shape: PackedVector2Array) -> PackedVector2Array:
	var result: PackedVector2Array = []
	for point: Vector2 in shape:
		result.append(Vector2(-point.x, point.y))
	result.reverse()
	return result


static func _divided(shape: PackedVector2Array) -> PackedVector2Array:
	var result: PackedVector2Array = []
	for index: int in shape.size():
		var from: Vector2 = shape[index]
		var to: Vector2 = shape[(index + 1) % shape.size()]
		var parts: int = ceili(from.distance_to(to) / _LONGEST_EDGE)
		for part: int in parts:
			result.append(from.lerp(to, part / float(parts)))
	return result
