class_name BusPlacement
extends RefCounted
## Findet Stützpunkte, mit denen ein Bus ordentlich in seiner Fahrspur steht.

const _SEARCH: float = 14.0
const _FOLLOW: float = 6.0
## Abstand der Busmitte vom rechten Fahrbahnrand.
const _EDGE_GAP: float = 1.62


## Stützpunkte ab der Vorderachse bei [param place], Fahrtrichtung [param travel]. Es zählt die
## nächste Straße im Raum. Leer, wenn keine in der Nähe ist.
static func anchors_at(
	index: WorldIndex, stations: PackedFloat32Array, place: Vector3, travel: Vector2,
	reach: float = _SEARCH
) -> PackedVector3Array:
	var spot: RoadSpot = index.road_spot_at(place, reach)
	if spot == null:
		return []
	return _continue(index, stations, [_lane_point(spot, travel)], _ahead(spot, travel))


## Stützpunkte auf dem Weg einer Linie; die vordere Tür bei Station [param door] steht genau am Halt.
static func anchors_at_stop(
	index: WorldIndex, stations: PackedFloat32Array, route: LineRoute, stop: LineStop, door: float
) -> PackedVector3Array:
	const NEAR: float = 2.0
	var result: PackedVector3Array = []
	for station: float in stations:
		var distance: float = stop.distance + door - station
		if distance < 0.0:
			break
		result.append(route.point_at(distance))
	# Lange Busse reichen am Anfang mancher Linien über deren Weg hinaus.
	return _continue(index, stations, result, (route.point_at(NEAR) - route.point_at(0.0)).normalized())


## Ergänzt fehlende Stützpunkte nach hinten: der Fahrspur nach, an Einmündungen und Straßenenden
## geradeaus mit gleicher Steigung. [param ahead] zeigt am letzten Stützpunkt in Fahrtrichtung.
static func _continue(
	index: WorldIndex, stations: PackedFloat32Array, anchors: PackedVector3Array, ahead: Vector3
) -> PackedVector3Array:
	const LEAST_ALONG: float = 0.75
	const TOLERANCE: float = 0.3
	for number: int in range(anchors.size(), stations.size()):
		var length: float = stations[number] - stations[number - 1]
		var next: Vector3 = anchors[-1] - ahead * length
		var spot: RoadSpot = index.road_spot_at(next, _FOLLOW)
		if spot != null:
			var way: Vector3 = _ahead(spot, Vector2(ahead.x, ahead.z))
			var lane: Vector3 = _lane_point(spot, Vector2(ahead.x, ahead.z))
			var moved: float = lane.distance_to(anchors[-1])
			if way.dot(ahead) > LEAST_ALONG and absf(moved / length - 1.0) < TOLERANCE:
				next = lane
				ahead = way
		anchors.append(next)
	return anchors


## Straßenrichtung mit Steigung, so gedreht, dass sie zu [param travel] passt.
static func _ahead(spot: RoadSpot, travel: Vector2) -> Vector3:
	var heading: Vector3 = spot.heading()
	return heading if Vector2(heading.x, heading.z).dot(travel) >= 0.0 else -heading


static func _lane_point(spot: RoadSpot, travel: Vector2) -> Vector3:
	var heading: Vector3 = spot.heading()
	var side: float = 1.0 if Vector2(heading.x, heading.z).dot(travel) >= 0.0 else -1.0
	var offset: float = maxf(0.0, spot.half() - _EDGE_GAP)
	return spot.at(0.0, side * offset)
