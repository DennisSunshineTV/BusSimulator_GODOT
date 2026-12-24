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


static var bus: BusSpec.Id = BusSpec.Id.SOLO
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
	id: String, village: String, stop_name: String, number: int, line: String, destination: String
) -> StartPoint:
	var point: StartPoint = StartPoint.new()
	point.id = id
	point.village = village
	point.stop_name = stop_name
	point.number = number
	point.line = line
	point.destination = destination
	return point


static func current_start() -> StartPoint:
	return start_points()[start]


## Übernimmt [code]--bus=[/code] und [code]--start=[/code] aus der Kommandozeile.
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
	var points: Array[StartPoint] = start_points()
	for index: int in points.size():
		if points[index].id == options.start:
			start = index
