class_name BusPlacement
extends RefCounted
## Findet Stützpunkte, mit denen ein Bus ordentlich in seiner Fahrspur steht.

const _SEARCH: float = 14.0
const _FOLLOW: float = 6.0
## Abstand der Busmitte vom rechten Fahrbahnrand.
const _EDGE_GAP: float = 1.62


## Stützpunkte ab der Vorderachse bei [param place], Fahrtrichtung [param travel].
## Leer, wenn keine Straße in der Nähe ist.
static func anchors_at(
	index: WorldIndex, stations: PackedFloat32Array, place: Vector2, travel: Vector2,
	reach: float = _SEARCH
) -> PackedVector3Array:
	var spot: RoadSpot = index.road_spot(place, reach)
	if spot == null:
		return []
	var result: PackedVector3Array = []
	var direction: Vector2 = travel
	var point: Vector3 = _lane_point(spot, direction)
	result.append(point)
	for number: int in range(1, stations.size()):
		direction = _along(spot, direction)
		var step: Vector2 = direction * (stations[number] - stations[number - 1])
		var next: Vector2 = Vector2(point.x, point.z) - step
		var found: RoadSpot = index.road_spot(next, _FOLLOW)
		if found != null and absf(_along(found, direction).dot(direction)) > 0.75:
			spot = found
			point = _lane_point(spot, direction)
		else:
			# Hinter einer Einmündung geradeaus weiter.
			point = Vector3(next.x, point.y, next.y)
		result.append(point)
	return result


## Stützpunkte an einer Haltestelle: Die Vorderachse steht kurz vor dem Mast.
static func anchors_at_stop(
	index: WorldIndex, stations: PackedFloat32Array, stop: BusStop
) -> PackedVector3Array:
	# Rechts der Fahrtrichtung steht der Mast, links von ihm die Straße.
	var travel: Vector2 = Vector2(-stop.facing.y, stop.facing.x)
	var place: Vector2 = Vector2(stop.position.x, stop.position.z) - travel * 1.6
	return anchors_at(index, stations, place, travel)


static func find_stop(data: WorldData, stop_name: String, number: int) -> BusStop:
	var found: int = 0
	for stop: BusStop in data.bus_stops:
		if stop.name == stop_name:
			if found == number:
				return stop
			found += 1
	return null


## Straßenrichtung, so gedreht, dass sie zu [param travel] passt.
static func _along(spot: RoadSpot, travel: Vector2) -> Vector2:
	var heading: Vector3 = spot.heading()
	var flat: Vector2 = Vector2(heading.x, heading.z).normalized()
	return flat if flat.dot(travel) >= 0.0 else -flat


static func _lane_point(spot: RoadSpot, travel: Vector2) -> Vector3:
	var heading: Vector3 = spot.heading()
	var side: float = 1.0 if Vector2(heading.x, heading.z).dot(travel) >= 0.0 else -1.0
	var offset: float = maxf(0.0, spot.geometry.segment.width * 0.5 - _EDGE_GAP)
	return spot.at(0.0, side * offset)
