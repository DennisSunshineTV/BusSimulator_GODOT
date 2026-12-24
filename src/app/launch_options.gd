class_name LaunchOptions
extends RefCounted
## Wertet die Kommandozeilenargumente nach [code]--[/code] aus.

## Leistungsanzeige beim Start einblenden.
var overlay: bool = false
var benchmark: bool = false
var benchmark_seconds: float = 8.0
var capture_views: bool = false
## Erzwungene Qualitätsstufe (low, medium, high, ultra) für automatisierte Läufe.
var quality: String = ""
## Startszene: menu, world oder lookdev. Leer wählt das Hauptmenü, bei
## automatisierten Läufen und mit [code]--bus[/code] die Spielwelt.
var scene: String = ""
## Fährt sofort mit diesem Bus los: solo, gelenk, doppelgelenk oder reise.
var bus: String = ""
## Startpunkt der freien Fahrt, etwa plaidter oder bahnhof.
var start: String = ""
## Liniennummer für eine Fahrt nach Fahrplan und Teil des Fahrtziels, etwa 350 und koblenz.
var line: String = ""
var direction: String = ""
## Uhrzeit als Stunde oder „hh:mm“; leer übernimmt die Einstellung.
var time: String = ""
## Wetter: wechselhaft, sonnig, heiter, bedeckt, regen, starkregen, nebel oder schnee.
var weather: String = ""
## Jahreszeit: fruehling, sommer, herbst oder winter.
var season: String = ""
## Kommagetrennte Auswahl von Prüfansichten; leer nimmt alle auf.
var views: String = ""
var run_tests: bool = false
## Einzelne Testgruppe (unit, integration, driving); leer führt alle aus.
var suite: String = ""
## Nur Testdateien, deren Name diesen Text enthält.
var only: String = ""
## Teil der Testdateien, etwa 2/3; leer nimmt alle.
var share: String = ""

static var _current: LaunchOptions


static func current() -> LaunchOptions:
	if _current == null:
		_current = parse(OS.get_cmdline_user_args())
	return _current


static func parse(arguments: PackedStringArray) -> LaunchOptions:
	var options: LaunchOptions = LaunchOptions.new()
	for argument: String in arguments:
		var option: String = argument.get_slice("=", 0)
		var value: String = argument.substr(option.length() + 1)
		match option:
			"--benchmark":
				options.benchmark = true
			"--benchmark-seconds":
				if value.is_valid_float():
					options.benchmark_seconds = clampf(value.to_float(), 1.0, 600.0)
			"--capture-views":
				options.capture_views = true
			"--overlay":
				options.overlay = true
			"--scene":
				options.scene = value
			"--bus":
				options.bus = value
			"--start":
				options.start = value
			"--line":
				options.line = value
			"--direction":
				options.direction = value
			"--time":
				options.time = value
			"--weather":
				options.weather = value
			"--season":
				options.season = value
			"--views":
				options.views = value
			"--quality":
				options.quality = value.to_upper()
			"--tests":
				options.run_tests = true
			"--suite":
				options.suite = value
			"--only":
				options.only = value
			"--share":
				options.share = value
			_:
				GameLog.warning("Start", "Unbekanntes Argument: %s" % argument)
	return options


## Automatisierte Läufe dürfen die Einstellungen des Spielers nicht verändern.
func is_automated() -> bool:
	return benchmark or capture_views or run_tests
