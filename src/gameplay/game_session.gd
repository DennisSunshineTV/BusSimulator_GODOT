class_name GameSession
extends RefCounted
## Auswahl des Spielers, die den Wechsel vom Hauptmenü in die Spielwelt übersteht.


## Haltestelle, an der eine freie Fahrt beginnt, mit der Linie, nach der der Bus dort beschildert ist.
class StartPoint:
	extends RefCounted
	var stop: LineStop
	var route: LineRoute

	func title() -> String:
		return stop.full_name()


enum Mode { LINE, FREE }

const _FIRST_START: String = "Plaidter Straße"

static var bus: BusSpec.Id = BusSpec.Id.SOLO
static var mode: Mode = Mode.LINE
static var line: String = "350"
## Fahrtrichtung in [method LineNetwork.directions].
static var direction: int = 0
## Abfahrt in Minuten nach Mitternacht; -1 nimmt die nächste nach der eingestellten Uhrzeit.
static var departure: int = -1
## Startpunkt der freien Fahrt.
static var start: StartPoint
## Ob die Spielwelt mit Bus startet; sonst fliegt nur die freie Kamera.
static var is_driving: bool = false

static var _points: Array[StartPoint] = []


## Alle Haltestellen der Spielwelt, jede einmal.
static func start_points() -> Array[StartPoint]:
	if _points.is_empty():
		var known: Dictionary[int, bool] = {}
		for name: String in LineNetwork.shared().lines():
			var routes: Array[LineRoute] = LineNetwork.shared().directions(name)
			# Fahrten in die Stadt stehen vorn.
			routes.reverse()
			for candidate: LineRoute in routes:
				for index: int in candidate.stops.size() - 1:
					if candidate.stops[index].number not in known:
						known[candidate.stops[index].number] = true
						var point: StartPoint = StartPoint.new()
						point.stop = candidate.stops[index]
						point.route = candidate
						_points.append(point)
	return _points


static func current_start() -> StartPoint:
	if start == null:
		start = find_start(_FIRST_START)
	return start


## Startpunkt, in dessen Namen [param words] vorkommt, auf Wunsch in Richtung
## [param destination]; sonst [code]null[/code]. Umlaute dürfen als „ae“, „oe“, „ue“ geschrieben sein.
static func find_start(words: String, destination: String = "") -> StartPoint:
	if not destination.is_empty():
		return _find_toward(words, destination)
	for point: StartPoint in start_points():
		if _spelled_out(words) in _spelled_out(point.title()):
			return point
	return null


## An vielen Haltestellen fahren mehrere Linien ab; hier zählt jede.
static func _find_toward(words: String, destination: String) -> StartPoint:
	for candidate: LineRoute in LineNetwork.shared().routes:
		if not candidate.destination.containsn(destination):
			continue
		for index: int in candidate.stops.size() - 1:
			if _spelled_out(words) in _spelled_out(candidate.stops[index].full_name()):
				var point: StartPoint = StartPoint.new()
				point.stop = candidate.stops[index]
				point.route = candidate
				return point
	return null


static func _spelled_out(text: String) -> String:
	return text.to_lower().replace("ä", "ae").replace("ö", "oe").replace("ü", "ue").replace("ß", "ss")


static func route() -> LineRoute:
	var routes: Array[LineRoute] = LineNetwork.shared().directions(line)
	return routes[mini(direction, routes.size() - 1)]


## Die gewählte Fahrt nach Fahrplan.
static func trip() -> Trip:
	var chosen: LineRoute = route()
	var leaves: int = departure
	if leaves not in chosen.departures:
		leaves = chosen.next_departure(Atmosphere.hours * 60.0)
	return Trip.create(chosen, leaves)


## Übernimmt Bus und Linie oder Startpunkt aus der Kommandozeile. Mit [code]--bus=[/code] allein
## beginnt eine freie Fahrt.
static func apply(options: LaunchOptions) -> void:
	is_driving = false
	if options.bus.is_empty():
		return
	var which: int = BusSpec.id_of(options.bus)
	if which < 0:
		GameLog.warning("Start", "Unbekannter Bus: %s" % options.bus)
		return
	bus = which as BusSpec.Id
	is_driving = true
	mode = Mode.FREE if options.line.is_empty() else Mode.LINE
	if mode == Mode.LINE:
		_choose_line(options)
	if not options.start.is_empty():
		start = find_start(options.start, options.direction)
		if start == null:
			GameLog.warning("Start", "Unbekannte Haltestelle: %s" % options.start)


static func _choose_line(options: LaunchOptions) -> void:
	if options.line not in LineNetwork.shared().lines():
		GameLog.warning("Start", "Unbekannte Linie: %s" % options.line)
		return
	line = options.line
	direction = 0
	departure = -1
	var routes: Array[LineRoute] = LineNetwork.shared().directions(line)
	for index: int in routes.size():
		if not options.direction.is_empty() and routes[index].destination.containsn(options.direction):
			direction = index
