class_name LineNetwork
extends Resource
## Alle Buslinien der Spielwelt, erzeugt von [code]tools/world_import[/code]. Klein genug, dass
## das Hauptmenü sie ohne die Weltdaten laden kann.

const PATH: String = "res://data/world/lines.res"

@export var routes: Array[LineRoute] = []

static var _shared: LineNetwork


static func shared() -> LineNetwork:
	if _shared == null:
		_shared = load(PATH)
	return _shared


## Liniennummern in Anzeigereihenfolge: die Linie mit den meisten Halten zuerst.
func lines() -> PackedStringArray:
	var most: Dictionary[String, int] = {}
	for route: LineRoute in routes:
		var known: int = most.get(route.line, 0)
		most[route.line] = maxi(known, route.stops.size())
	var names: Array[String] = most.keys()
	names.sort_custom(func(a: String, b: String) -> bool:
		return most[a] > most[b] if most[a] != most[b] else a < b
	)
	return PackedStringArray(names)


## Beide Fahrtrichtungen einer Linie.
func directions(line: String) -> Array[LineRoute]:
	return routes.filter(func(route: LineRoute) -> bool: return route.line == line)


## Gegenrichtung oder [code]null[/code].
func reverse_of(route: LineRoute) -> LineRoute:
	for other: LineRoute in directions(route.line):
		if other != route:
			return other
	return null
