class_name Trip
extends RefCounted
## Eine bestimmte Abfahrt einer Linie.

## Aufenthalt, der in der Fahrzeit zwischen zwei Halten steckt, in Minuten.
const _DWELL: float = 0.4

var route: LineRoute
## Abfahrt an der ersten Haltestelle in Minuten nach Mitternacht.
var departure: int


static func create(p_route: LineRoute, p_departure: int) -> Trip:
	var trip: Trip = Trip.new()
	trip.route = p_route
	trip.departure = p_departure
	return trip


## Planmäßige Abfahrt an einem Halt in Minuten nach Mitternacht.
func planned(index: int) -> int:
	return departure + route.stops[index].minute


func planned_text(index: int) -> String:
	return Timetable.clock_text(planned(index))


## Zeit, zu der der Bus laut Plan an einer Stelle der Linie wäre.
func planned_at(distance: float) -> float:
	var next: int = 1
	while next < route.stops.size() - 1 and route.stops[next].distance < distance:
		next += 1
	var from: float = route.seconds_at(route.stops[next - 1].distance)
	var to: float = route.seconds_at(route.stops[next].distance)
	var share: float = clampf((route.seconds_at(distance) - from) / maxf(to - from, 1.0), 0.0, 1.0)
	return lerpf(planned(next - 1), planned(next) - _DWELL, share)


func is_last(index: int) -> bool:
	return index == route.stops.size() - 1
