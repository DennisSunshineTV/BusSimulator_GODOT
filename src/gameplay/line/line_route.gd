class_name LineRoute
extends Resource
## Eine Fahrtrichtung einer Buslinie: Fahrweg, Haltestellen und Abfahrten.

@export var line: String
## Endhaltestellen laut Linie; sie liegen meist außerhalb der Spielwelt.
@export var origin: String
@export var destination: String
@export var via: String
## Mitte der Fahrspur, vom ersten bis zum letzten Halt mit etwas Auslauf.
@export var path: PackedVector3Array
## Zurückgelegte Strecke je Punkt in Metern.
@export var distances: PackedFloat32Array
## Reine Fahrzeit in Sekunden je Punkt, mit einem Stopp an jedem Halt.
@export var seconds: PackedFloat32Array
## Tempolimit in km/h je Punkt.
@export var limits: PackedByteArray
@export var stops: Array[LineStop] = []
## Abfahrten an der ersten Haltestelle in Minuten nach Mitternacht.
@export var departures: PackedInt32Array


func title() -> String:
	return "%s  %s" % [line, destination]


func length() -> float:
	return distances[-1]


## Planmäßige Dauer in Minuten.
func duration() -> int:
	return stops[-1].minute


## Nächste Abfahrt ab [param minute], nach Betriebsschluss die erste des Folgetags.
func next_departure(minute: float) -> int:
	for departure: int in departures:
		if departure >= minute:
			return departure
	return departures[0]


func index_at(distance: float) -> int:
	return clampi(distances.bsearch(distance), 1, path.size() - 1)


func point_at(distance: float) -> Vector3:
	var index: int = index_at(distance)
	var step: float = maxf(distances[index] - distances[index - 1], 0.001)
	return path[index - 1].lerp(path[index], clampf((distance - distances[index - 1]) / step, 0.0, 1.0))


func seconds_at(distance: float) -> float:
	var index: int = index_at(distance)
	var step: float = maxf(distances[index] - distances[index - 1], 0.001)
	return lerpf(seconds[index - 1], seconds[index], clampf((distance - distances[index - 1]) / step, 0.0, 1.0))


## Waagerechte Fahrtrichtung.
func heading_at(distance: float) -> Vector2:
	var index: int = index_at(distance)
	var step: Vector3 = path[index] - path[index - 1]
	return Vector2(step.x, step.z).normalized()


func limit_at(distance: float) -> int:
	return limits[index_at(distance)]


## Strecke des nächsten Punkts der Linie zwischen [param from] und [param to].
func locate(place: Vector2, from: float, to: float) -> float:
	var best: float = INF
	var result: float = from
	for index: int in range(index_at(from), index_at(to) + 1):
		var a: Vector2 = Vector2(path[index - 1].x, path[index - 1].z)
		var b: Vector2 = Vector2(path[index].x, path[index].z)
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(place, a, b)
		var gap: float = closest.distance_squared_to(place)
		if gap < best:
			best = gap
			result = distances[index - 1] + a.distance_to(closest)
	return clampf(result, from, to)
