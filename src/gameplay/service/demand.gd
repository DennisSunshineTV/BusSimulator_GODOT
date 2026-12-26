class_name Demand
extends RefCounted
## Wer mitfahren will: verteilt Fahrgäste nach Uhrzeit, Lage und Wetter auf die Halte.

## Fahrgäste je Halt zur Mittagszeit.
const _USUAL: float = 2.3
const _MOST_AT_STOP: int = 14
## Anteil der Fahrgäste, die über die letzte Haltestelle hinausfahren.
const _BEYOND_SHARE: float = 0.35
## So viele Halte fährt höchstens jemand mit; sonst füllten sich lange Linien immer weiter.
const _LONGEST_RIDE: int = 12

var riders: Array[Rider] = []


## Dieselbe Fahrt hat immer dieselben Fahrgäste. An jedem Halt warten höchstens so viele, wie im Bus
## mit [param places] Sitz- und Stehplätzen noch unterkommen.
static func create(trip: Trip, seats: int, places: int, weather: Weather) -> Demand:
	# Am Gang sitzt niemand, der den am Fenster beim Aussteigen aufhielte; so bleiben Sitze frei.
	const SEATS_FILLED: float = 0.52
	const STANDING_FILLED: float = 0.9
	var most: int = floori(mini(seats, places) * SEATS_FILLED + maxi(places - seats, 0) * STANDING_FILLED)
	var demand: Demand = Demand.new()
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = hash("%s %d" % [trip.route.title(), trip.departure])
	var stops: Array[LineStop] = trip.route.stops
	var level: float = rush(trip.departure / 60.0) * sqrt(seats / 34.0)
	# Bei Regen fährt mancher Bus statt Rad.
	level *= 1.0 + 0.2 * weather.rain
	var last: int = stops.size() - 1
	var early: int = roundi(random.randf_range(2.0, 6.0) * level)
	for _index: int in mini(early, floori(seats * 0.5)):
		demand._add(random, Rider.ABOARD, _pick_goal(random, 0, last))
	for index: int in last:
		var usual: float = _USUAL * level * _weight(stops[index], index)
		var room: int = most - demand._aboard_after(index)
		var count: int = clampi(_poisson(random, usual), 0, clampi(room, 0, _MOST_AT_STOP))
		for _number: int in count:
			demand._add(random, index, _pick_goal(random, index + 1, last))
	return demand


func _add(random: RandomNumberGenerator, from: int, to: int) -> void:
	var rider: Rider = Rider.new()
	rider.from = from
	rider.to = to
	# Jeder sieht anders aus: Die Schrittweite ist teilerfremd zum Vorrat an Menschen.
	rider.number = riders.size() * 29 + PeopleStock.VARIANTS * random.randi_range(0, 9999)
	var draw: float = random.randf()
	rider.ticket = (
		Rider.Ticket.PASS if draw < 0.55 else Rider.Ticket.PHONE if draw < 0.82 else Rider.Ticket.CASH
	)
	if from == Rider.ABOARD:
		rider.state = Rider.State.RIDING
	riders.append(rider)


## Wer nach dem Halt [param stop] noch im Bus sitzt, ohne die dort Zugestiegenen.
func _aboard_after(stop: int) -> int:
	return riders.filter(
		func(rider: Rider) -> bool: return rider.to > stop or rider.to == Rider.BEYOND
	).size()


static func _pick_goal(random: RandomNumberGenerator, first: int, last: int) -> int:
	if last - first < _LONGEST_RIDE and random.randf() < _BEYOND_SHARE:
		return Rider.BEYOND
	return random.randi_range(first, mini(last, first + _LONGEST_RIDE - 1))


## Erste Haltestellen und Ortsmitten sind besser besucht als Halte vor dem Ort.
static func _weight(stop: LineStop, index: int) -> float:
	const BUSY: PackedStringArray = ["Raiffeisenplatz", "Kirche", "Alter Bahnhof", "Schillerstraße"]
	const QUIET: PackedStringArray = ["Flöcksmühle", "Oberholz", "Industriepark", "Waldmühle", "Flugplatz"]
	var weight: float = 1.5 if stop.name in BUSY else 0.45 if stop.name in QUIET else 1.0
	return weight * (1.25 if index == 0 else 1.0)


## Andrang nach Tageszeit: Schüler und Pendler am Morgen, Schulschluss, Feierabend.
static func rush(hour: float) -> float:
	var level: float = 0.25 + 0.75 * smoothstep(5.0, 8.0, hour) * smoothstep(22.5, 18.5, hour)
	level += 1.3 * exp(-pow((hour - 7.3) / 0.7, 2.0))
	level += 0.8 * exp(-pow((hour - 13.1) / 0.7, 2.0))
	level += 0.7 * exp(-pow((hour - 16.8) / 1.1, 2.0))
	return level


static func _poisson(random: RandomNumberGenerator, mean: float) -> int:
	var limit: float = exp(-mean)
	var product: float = random.randf()
	var count: int = 0
	while product > limit:
		product *= random.randf()
		count += 1
	return count


func waiting_at(stop: int) -> Array[Rider]:
	return riders.filter(
		func(rider: Rider) -> bool: return rider.from == stop and rider.state == Rider.State.WAITING
	)


## Fahrgäste im Bus, die an diesem Halt aussteigen wollen.
func leaving_at(stop: int) -> Array[Rider]:
	return riders.filter(func(rider: Rider) -> bool: return rider.to == stop and rider.is_in_bus())


func aboard() -> int:
	return riders.filter(func(rider: Rider) -> bool: return rider.is_in_bus()).size()
