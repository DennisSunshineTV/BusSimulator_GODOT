class_name Timetable
extends RefCounted
## Rechnet Fahrzeiten zwischen den Halten und daraus den Fahrplan.

## Bequemes Fahren mit stehenden Fahrgästen, m/s².
const _ACCELERATION: float = 0.75
const _DECELERATION: float = 0.8
const _LATERAL: float = 1.3
## So viel des Tempolimits schöpft ein Fahrplan aus.
const _LIMIT_SHARE: float = 0.88
const _DWELL_SECONDS: float = 20.0
## Zuschlag für Abbiegen, Gegenverkehr und Rangieren an der Haltestelle.
const _RESERVE: float = 1.08
const _TOP_SPEED: float = 80.0


## Rechnet die Fahrzeit entlang der Linie und trägt an jedem Halt die planmäßige Abfahrt in
## ganzen Minuten ein.
static func plan_stops(route: LineRoute) -> void:
	route.seconds.resize(route.path.size())
	var places: PackedFloat32Array = [0.0]
	for stop: LineStop in route.stops:
		places.append(stop.distance)
	places.append(route.length())
	for index: int in range(1, places.size()):
		_add_driving_time(route, places[index - 1], places[index])
	var minutes: float = 0.0
	for index: int in range(1, route.stops.size()):
		var driving: float = (
			route.seconds_at(route.stops[index].distance) - route.seconds_at(route.stops[index - 1].distance)
		)
		minutes += (driving * _RESERVE + _DWELL_SECONDS) / 60.0
		route.stops[index].minute = maxi(ceili(minutes), route.stops[index - 1].minute + 1)


static func _add_driving_time(route: LineRoute, from: float, to: float) -> void:
	var speeds: PackedFloat32Array = speed_profile(route, from, to)
	var first: int = route.index_at(from)
	for index: int in range(1, speeds.size()):
		var step: float = route.distances[first + index] - route.distances[first + index - 1]
		route.seconds[first + index] = (
			route.seconds[first + index - 1] + step / maxf((speeds[index - 1] + speeds[index]) * 0.5, 0.8)
		)


## Tempo in m/s an jedem Punkt der Linie zwischen zwei Halten.
static func speed_profile(route: LineRoute, from: float, to: float) -> PackedFloat32Array:
	var first: int = route.index_at(from)
	var last: int = maxi(route.index_at(to), first + 1)
	var result: PackedFloat32Array = []
	for index: int in range(first, last + 1):
		result.append(minf(
			minf(route.limits[index], _TOP_SPEED) * _LIMIT_SHARE / 3.6, _corner_speed(route, index)
		))
	result[0] = 0.0
	result[-1] = 0.0
	for index: int in range(1, result.size()):
		var step: float = route.distances[first + index] - route.distances[first + index - 1]
		result[index] = minf(result[index], sqrt(result[index - 1] ** 2 + 2.0 * _ACCELERATION * step))
	for index: int in range(result.size() - 2, -1, -1):
		var step: float = route.distances[first + index + 1] - route.distances[first + index]
		result[index] = minf(result[index], sqrt(result[index + 1] ** 2 + 2.0 * _DECELERATION * step))
	return result


static func _corner_speed(route: LineRoute, index: int) -> float:
	const SPAN: int = 3
	var before: int = maxi(index - SPAN, 0)
	var after: int = mini(index + SPAN, route.path.size() - 1)
	var a: Vector3 = route.path[index] - route.path[before]
	var b: Vector3 = route.path[after] - route.path[index]
	var turn: float = absf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)))
	var length: float = (route.distances[after] - route.distances[before]) * 0.5
	return sqrt(_LATERAL * maxf(length, 1.0) / maxf(turn, 0.0005))


## Abfahrten in festem Takt; jede Richtung bekommt ihre eigene Minute.
static func departures(
	route: LineRoute, interval: int, first_hour: int, last_hour: int
) -> PackedInt32Array:
	const RASTER: int = 5
	var slots: int = maxi(floori(float(interval) / RASTER), 1)
	var minute: int = posmod(hash(route.line + route.destination), slots) * RASTER + 2
	var result: PackedInt32Array = []
	for departure: int in range(first_hour * 60 + minute, last_hour * 60 + 1, interval):
		result.append(departure)
	return result


## Uhrzeit wie „07:32“.
static func clock_text(minutes: float) -> String:
	var whole: int = posmod(floori(minutes), 1440)
	return "%02d:%02d" % [floori(whole / 60.0), whole % 60]


## Abweichung vom Fahrplan in ganzen Minuten.
static func delay_text(minutes: float) -> String:
	var whole: int = roundi(minutes)
	if whole == 0:
		return "pünktlich"
	return "%s%d min" % ["+" if whole > 0 else "−", absi(whole)]
