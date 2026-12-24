class_name GameSession
extends RefCounted
## Auswahl des Spielers, die den Wechsel vom Hauptmenü in die Spielwelt übersteht.


class StartPoint:
	extends RefCounted
	var id: String
	var village: String
	var stop_name: String
	## Wievielte Haltestelle dieses Namens.
	var number: int
	var line: String
	var destination: String

	func title() -> String:
		return "%s, %s" % [village, stop_name]


enum Mode { LINE, FREE }

static var bus: BusSpec.Id = BusSpec.Id.SOLO
static var mode: Mode = Mode.LINE
static var line: String = "350"
## Fahrtrichtung in [method LineNetwork.directions].
static var direction: int = 0
## Abfahrt in Minuten nach Mitternacht; -1 nimmt die nächste nach der eingestellten Uhrzeit.
static var departure: int = -1
## Startpunkt der freien Fahrt.
static var start: int = 0
## Ob die Spielwelt mit Bus startet; sonst fliegt nur die freie Kamera.
static var is_driving: bool = false


static func start_points() -> Array[StartPoint]:
	return [
		_point("plaidter", "Ochtendung", "Plaidter Straße", 0, "350", "Koblenz Hauptbahnhof"),
		_point("langenberg", "Ochtendung", "Langenbergstraße", 0, "350", "Mayen Obertor/Burg"),
		_point("bahnhof", "Bassenheim", "Alter Bahnhof", 0, "350", "Mayen Obertor/Burg"),
		_point("saessel", "Bassenheim", "Im Sässel", 1, "350", "Mayen Obertor/Burg"),
	]


static func _point(
	id: String, village: String, stop_name: String, number: int, p_line: String, destination: String
) -> StartPoint:
	var point: StartPoint = StartPoint.new()
	point.id = id
	point.village = village
	point.stop_name = stop_name
	point.number = number
	point.line = p_line
	point.destination = destination
	return point


static func current_start() -> StartPoint:
	return start_points()[start]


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
	var points: Array[StartPoint] = start_points()
	for index: int in points.size():
		if points[index].id == options.start:
			start = index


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
