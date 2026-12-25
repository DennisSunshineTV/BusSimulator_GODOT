extends TestCase
## Prüft die Auswahl der Fahrt: Haltestellen, Abfahrten und Kommandozeile.

var _bus: BusSpec.Id = GameSession.bus
var _mode: GameSession.Mode = GameSession.mode
var _line: String = GameSession.line
var _direction: int = GameSession.direction
var _departure: int = GameSession.departure
var _start: GameSession.StartPoint = GameSession.start


func _exit_tree() -> void:
	GameSession.bus = _bus
	GameSession.mode = _mode
	GameSession.line = _line
	GameSession.direction = _direction
	GameSession.departure = _departure
	GameSession.start = _start
	GameSession.is_driving = false


func test_every_stop_is_a_start_point_once() -> void:
	var numbers: Dictionary[int, bool] = {}
	for point: GameSession.StartPoint in GameSession.start_points():
		check(point.stop.number not in numbers, "%s nur einmal" % point.title())
		numbers[point.stop.number] = true
		check(point.stop in point.route.stops, "%s gehört zur Linie" % point.title())
	check(numbers.size() > 20, "%d Startpunkte" % numbers.size())


func test_stops_are_found_by_name() -> void:
	check_equal(GameSession.find_start("Im Sässel").stop.name, "Im Sässel", "Mit Umlaut")
	check_equal(GameSession.find_start("im saessel").stop.name, "Im Sässel", "Ohne Umlaut")
	check_equal(GameSession.find_start("plaidter strasse").stop.name, "Plaidter Straße", "Ohne ß")
	var back: GameSession.StartPoint = GameSession.find_start("Plaidter Straße", "Mayen")
	check("Mayen" in back.route.destination, "Richtung Mayen")
	check(back.stop != GameSession.find_start("Plaidter Straße", "Koblenz").stop, "Andere Straßenseite")
	check(GameSession.find_start("Atlantis") == null, "Unbekannte Haltestelle")


func test_trip_takes_the_next_departure() -> void:
	GameSession.line = "350"
	GameSession.direction = 0
	var departures: PackedInt32Array = GameSession.route().departures
	GameSession.departure = departures[2]
	check_equal(GameSession.trip().departure, departures[2], "Gewählte Abfahrt")
	GameSession.departure = -1
	check(GameSession.trip().departure in departures, "Sonst die nächste im Fahrplan")


func test_command_line_chooses_bus_line_and_start() -> void:
	GameSession.apply(LaunchOptions.parse(["--bus=doppelgelenk", "--start=saessel"]))
	check(GameSession.is_driving, "Fahrt gewünscht")
	check_equal(GameSession.mode, GameSession.Mode.FREE, "Ohne Linie eine freie Fahrt")
	check_equal(GameSession.bus, BusSpec.Id.DOUBLE_ARTICULATED, "Bus")
	check_equal(GameSession.current_start().stop.name, "Im Sässel", "Start")
	GameSession.apply(LaunchOptions.parse(["--bus=solo", "--line=302", "--direction=ochtendung"]))
	check_equal(GameSession.mode, GameSession.Mode.LINE, "Linienfahrt")
	check_equal(GameSession.trip().route.line, "302", "Linie")
	check("Ochtendung" in GameSession.trip().route.destination, "Richtung")
	GameSession.apply(LaunchOptions.parse([]))
	check(not GameSession.is_driving, "Ohne Angabe keine Fahrt")
