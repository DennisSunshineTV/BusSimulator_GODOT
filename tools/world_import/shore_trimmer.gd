class_name ShoreTrimmer
extends RefCounted
## Lässt Wege am Ufer enden, die in einem Gewässer auslaufen, etwa in gefluteten Gruben.

## Platz für die Böschung zwischen Weg und Wasser.
const _BANK: float = 5.0

var _extract: OsmExtract
var _waters: PolygonIndex = PolygonIndex.new()
var _uses: Dictionary[int, int] = {}


func _init(extract: OsmExtract, areas: Array[OsmExtract.Area]) -> void:
	_extract = extract
	for area: OsmExtract.Area in areas:
		if BasinPlanner.kind_of(area) >= 0:
			_waters.add(area.outer)


## Kürzt alle Wege, deren freies Ende im Wasser liegt, und liefert die verbleibenden.
func trim(ways: Array[OsmExtract.Way]) -> Array[OsmExtract.Way]:
	for way: OsmExtract.Way in ways:
		for node: int in way.nodes:
			_uses[node] = _uses.get(node, 0) + 1
	var result: Array[OsmExtract.Way] = []
	for way: OsmExtract.Way in ways:
		if way.tag("bridge") in ["", "no"]:
			for _end: int in 2:
				_cut_end(way)
				way.nodes.reverse()
		if way.nodes.size() > 1:
			result.append(way)
	return result


## Kürzt das hintere Ende bis vor das Ufer.
func _cut_end(way: OsmExtract.Way) -> void:
	const STEP: float = 0.5
	var last: int = -1
	while way.nodes.size() > 0 and _is_wet(way.nodes[-1]) and _uses[way.nodes[-1]] == 1:
		last = way.nodes[-1]
		way.nodes.remove_at(way.nodes.size() - 1)
	if last < 0 or way.nodes.is_empty() or _is_wet(way.nodes[-1]):
		return
	var from: Vector2 = _extract.positions[way.nodes[-1]]
	var to: Vector2 = _extract.positions[last]
	var reached: float = 0.0
	while not _waters.has(from + from.direction_to(to) * (reached + STEP)):
		reached += STEP
	reached -= _BANK
	if reached > STEP:
		var shore: int = _extract.add_node(from + from.direction_to(to) * reached)
		_uses[shore] = 1
		way.nodes.append(shore)


func _is_wet(node: int) -> bool:
	return _extract.positions.has(node) and _waters.has(_extract.positions[node])
