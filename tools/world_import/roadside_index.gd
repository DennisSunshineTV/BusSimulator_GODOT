class_name RoadsideIndex
extends RefCounted
## Kennt alle Fahrbahnen und Kreuzungen und findet für Dinge den Platz daneben.


## Stelle auf der Mittellinie einer Straße.
class Place:
	extends RefCounted
	var center: Vector2
	## Richtung, in der die Punkte des Abschnitts liegen.
	var direction: Vector2
	var segment: RoadSegment


## Abstand vom Bordstein an Kreuzungsecken und vom Fahrbahnrand.
const CORNER_GAP: float = 0.75
const ROADSIDE_GAP: float = 0.4

## Straßen, an denen Dinge aufgestellt werden (ohne Autobahn).
var edges: EdgeIndex = EdgeIndex.new()
var owners: Array[RoadSegment] = []

## Alle Fahrbahnen einschließlich der Autobahn, mit der Straßenklasse als Kennung.
var _carriageways: EdgeIndex = EdgeIndex.new()
## Größte halbe Breite je Strecke in [member _carriageways] und ob sie auf einer Brücke liegt.
var _carriageway_halves: PackedFloat32Array = []
var _carriageway_bridges: PackedByteArray = []
## Kreuzungsflächen und die Bordsteine an ihren Ecken; außerhalb liegt rechts der Kante.
var _crossings: PolygonIndex = PolygonIndex.new()
var _kerbs: EdgeIndex = EdgeIndex.new()


func _init(segments: Array[RoadSegment], junctions: Array[RoadJunction]) -> void:
	for segment: RoadSegment in segments:
		if not segment.is_drivable():
			continue
		if not segment.tunnel:
			# Bis in die Kreuzungen hinein und dazu so, wie die Kurven gerundet zu sehen sind.
			_add_carriageway(segment, segment.points, segment.halves())
			var geometry: RoadGeometry = RoadGeometry.create(segment)
			_add_carriageway(segment, geometry.points, geometry.halves)
		if segment.road_class != WorldTypes.RoadClass.MOTORWAY:
			_index_segment(segment, edges, owners)
	for number: int in junctions.size():
		_crossings.add(RoadCorridors.of_junction(junctions[number], 0.0)[0], number)
		for corner: PackedVector3Array in junctions[number].corners:
			for index: int in range(1, corner.size()):
				_kerbs.add(
					Vector2(corner[index - 1].x, corner[index - 1].z),
					Vector2(corner[index].x, corner[index].z), number
				)


func _add_carriageway(
	segment: RoadSegment, points: PackedVector3Array, halves: PackedFloat32Array
) -> void:
	for index: int in range(1, points.size()):
		_carriageways.add(
			Vector2(points[index - 1].x, points[index - 1].z), Vector2(points[index].x, points[index].z),
			segment.road_class
		)
		_carriageway_halves.append(maxf(halves[index - 1], halves[index]))
		_carriageway_bridges.append(1 if segment.bridge else 0)


static func _index_segment(
	segment: RoadSegment, index: EdgeIndex, segments: Array[RoadSegment]
) -> void:
	for number: int in range(1, segment.points.size()):
		var a: Vector3 = segment.points[number - 1]
		var b: Vector3 = segment.points[number]
		index.add(Vector2(a.x, a.z), Vector2(b.x, b.z), segments.size())
	segments.append(segment)


## Nächste Straße im Umkreis oder [code]null[/code]; Zufahrten kommen erst nach den Straßen.
func nearest(position: Vector2, radius: float = 40.0) -> Place:
	var best: float = radius
	var result: Place = null
	for edge: int in edges.near(position, radius):
		var a: Vector2 = edges.starts[edge]
		var b: Vector2 = edges.ends[edge]
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(position, a, b)
		var distance: float = closest.distance_to(position)
		var segment: RoadSegment = owners[edges.owners[edge]]
		if segment.road_class == WorldTypes.RoadClass.SERVICE:
			distance += 8.0
		if distance < best:
			best = distance
			result = Place.new()
			result.center = closest
			result.direction = (b - a).normalized()
			result.segment = segment
	return result


## Halbe Fahrbahnbreite an der Stelle, die [param place] am nächsten liegt.
static func half_at(segment: RoadSegment, place: Vector2) -> float:
	var halves: PackedFloat32Array = segment.halves()
	var best: float = INF
	var result: float = segment.width * 0.5
	for index: int in range(1, halves.size()):
		var a: Vector2 = Vector2(segment.points[index - 1].x, segment.points[index - 1].z)
		var b: Vector2 = Vector2(segment.points[index].x, segment.points[index].z)
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(place, a, b)
		var distance: float = closest.distance_to(place)
		if distance < best:
			best = distance
			result = lerpf(halves[index - 1], halves[index], a.distance_to(closest) / maxf(a.distance_to(b), 0.001))
	return result


## Richtung zur nächsten Straße.
func toward_road(position: Vector2) -> Vector2:
	var road: Place = nearest(position)
	return (road.center - position).normalized() if road != null else Vector2.DOWN


func direction_at(position: Vector2) -> Vector2:
	var road: Place = nearest(position)
	return road.direction if road != null else Vector2.ZERO


## Ob eine Stelle auf einer Fahrbahn oder Kreuzung oder höchstens [param gap] Meter daneben liegt.
## Brücken darüber und Straßen unterhalb von [param lowest] zählen nicht.
func is_on_road(
	position: Vector2, gap: float, lowest: WorldTypes.RoadClass = WorldTypes.LAST_DRIVABLE_CLASS
) -> bool:
	const WIDEST_HALF: float = 14.0
	for edge: int in _carriageways.near(position, WIDEST_HALF + gap):
		if _carriageways.owners[edge] > lowest or _carriageway_bridges[edge] == 1:
			continue
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
			position, _carriageways.starts[edge], _carriageways.ends[edge]
		)
		if closest.distance_to(position) < _carriageway_halves[edge] + gap:
			return true
	return lowest == WorldTypes.LAST_DRIVABLE_CLASS and _crossings.has(position)


## Schiebt eine Stelle [param gap] Meter neben die Fahrbahn, an Kreuzungen mindestens
## [param corner_gap] Meter vom Bordstein weg. Liefert [constant Vector2.INF], wenn dort kein
## Platz ist.
func off_roads(
	position: Vector2, corner_gap: float = CORNER_GAP, gap: float = ROADSIDE_GAP
) -> Vector2:
	const ATTEMPTS: int = 6
	for _attempt: int in ATTEMPTS:
		var moved: Vector2 = _off_carriageway(position, gap)
		if moved == position:
			moved = _off_crossing(position, corner_gap)
		if moved == position:
			return position
		position = moved
	return Vector2.INF


## Entscheidend ist die Fahrbahn, in die die Stelle am tiefsten hineinragt.
func _off_carriageway(position: Vector2, gap: float) -> Vector2:
	const SPARE: float = 0.05
	var deepest: float = SPARE
	var result: Vector2 = position
	for edge: int in _carriageways.near(position, 9.0):
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
			position, _carriageways.starts[edge], _carriageways.ends[edge]
		)
		var reach: float = _carriageway_halves[edge] + gap
		var depth: float = reach - closest.distance_to(position)
		if depth > deepest:
			deepest = depth
			result = closest + closest.direction_to(position) * reach
	return result


## Ausschwenkende Busse überstreichen die Ecken; dort bleibt mehr Platz als an gerader Strecke.
func _off_crossing(position: Vector2, corner_gap: float) -> Vector2:
	const REACH: float = 12.0
	const ROUNDING: float = 0.01
	var is_inside: bool = _crossings.has(position)
	var best: float = REACH if is_inside else corner_gap - ROUNDING
	var result: Vector2 = position
	for edge: int in _kerbs.near(position, best):
		var a: Vector2 = _kerbs.starts[edge]
		var b: Vector2 = _kerbs.ends[edge]
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(position, a, b)
		var distance: float = closest.distance_to(position)
		if distance >= best or a.is_equal_approx(b):
			continue
		var out: Vector2 = Vector2(a.y - b.y, b.x - a.x).normalized()
		if ((position - closest).dot(out) > 0.0) == is_inside:
			continue
		best = distance
		result = closest + out * corner_gap
	return result
