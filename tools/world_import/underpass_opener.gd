class_name UnderpassOpener
extends RefCounted
## Baut kurze Unterführungen offen: Die obere Straße erhält eine Brücke.

## So weit liegen die Widerlager neben der unteren Fahrbahn.
const _SHOULDER: float = 3.0

var _extract: OsmExtract
var _cuts: Dictionary[int, Array] = {}
## Wege je Endknoten.
var _ending_at: Dictionary[int, Array] = {}


func _init(extract: OsmExtract) -> void:
	_extract = extract


## Liefert die Wege, an Brücken geteilt.
func open(ways: Array[OsmExtract.Way]) -> Array[OsmExtract.Way]:
	for way: OsmExtract.Way in ways:
		for node: int in [way.nodes[0], way.nodes[-1]] as Array[int]:
			var list: Array = _ending_at.get_or_add(node, [])
			list.append(way)
	for lower: OsmExtract.Way in ways:
		if lower.tag("tunnel") in ["", "no"]:
			continue
		lower.tags.erase("tunnel")
		if lower.tag("layer").is_empty():
			lower.tags["layer"] = "-1"
		var line: PackedVector2Array = _extract.line_of(lower)
		var half: float = RoadAttributes.create_segment(lower).width * 0.5 + _SHOULDER
		for upper: OsmExtract.Way in ways:
			if upper == lower or upper.tag("layer").to_int() < 0 or upper.tag("bridge") == "yes":
				continue
			# Die eigene Fortsetzung hinter der Unterführung ist keine Kreuzung.
			if lower.nodes[0] in upper.nodes or lower.nodes[-1] in upper.nodes:
				continue
			var crossing: Vector2 = _crossing_of(_extract.line_of(upper), line)
			if crossing.x >= 0.0:
				var reach: float = half_span(half, RoadAttributes.create_segment(upper).width, crossing.y)
				_add_cut(upper, Vector2(crossing.x - reach, crossing.x + reach))
	var result: Array[OsmExtract.Way] = []
	for way: OsmExtract.Way in ways:
		if _cuts.has(way.id):
			result.append_array(_cut_bridges(way, _cuts[way.id]))
		else:
			result.append(way)
	return result


## Halbe Länge der Brücke, wenn darunter bis [param clear] Meter neben der Achse der unteren Straße
## Platz bleiben soll. Je spitzer der Winkel, desto länger; beide Kanten zählen.
static func half_span(clear: float, upper_width: float, angle: float) -> float:
	const DECK_EDGE: float = 0.8
	const SHARPEST: float = 0.35
	return (clear + (upper_width * 0.5 + DECK_EDGE) * absf(cos(angle))) / maxf(absf(sin(angle)), SHARPEST)


## Merkt eine Brücke vor. Reicht sie über das Ende eines Wegs hinaus, setzt sie sich auf dem
## nächsten derselben Art fort.
func _add_cut(way: OsmExtract.Way, span: Vector2) -> void:
	var length: float = _length_of(way)
	_note_cut(way, span)
	for at_end: bool in [false, true] as Array[bool]:
		var rest: float = span.y - length if at_end else -span.x
		if rest <= 0.0:
			continue
		var node: int = way.nodes[-1 if at_end else 0]
		for next: OsmExtract.Way in _ending_at[node]:
			if next == way or next.tag("highway") != way.tag("highway") or next.tag("ref") != way.tag("ref"):
				continue
			var further: float = _length_of(next)
			_note_cut(next, Vector2(0.0, rest) if next.nodes[0] == node else Vector2(further - rest, further))


func _length_of(way: OsmExtract.Way) -> float:
	var line: PackedVector2Array = _extract.line_of(way)
	var total: float = 0.0
	for index: int in range(1, line.size()):
		total += line[index - 1].distance_to(line[index])
	return total


func _note_cut(way: OsmExtract.Way, span: Vector2) -> void:
	var list: Array = _cuts.get_or_add(way.id, [])
	list.append(span)


## Strecke entlang [param line] bis zum Schnitt mit [param other] (x) und der Winkel dort (y);
## -1 ohne Schnitt.
static func _crossing_of(line: PackedVector2Array, other: PackedVector2Array) -> Vector2:
	var travelled: float = 0.0
	for i: int in range(1, line.size()):
		for j: int in range(1, other.size()):
			var hit: Variant = Geometry2D.segment_intersects_segment(
				line[i - 1], line[i], other[j - 1], other[j]
			)
			if hit != null:
				var point: Vector2 = hit
				return Vector2(
					travelled + line[i - 1].distance_to(point),
					(line[i] - line[i - 1]).angle_to(other[j] - other[j - 1])
				)
		travelled += line[i - 1].distance_to(line[i])
	return Vector2(-1.0, 0.0)


func _cut_bridges(way: OsmExtract.Way, spans: Array) -> Array[OsmExtract.Way]:
	spans.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var borders: PackedFloat32Array = []
	for span: Vector2 in spans:
		if borders.is_empty() or span.x > borders[-1] + 1.0:
			borders.append(span.x)
			borders.append(span.y)
		else:
			borders[-1] = maxf(borders[-1], span.y)
	var result: Array[OsmExtract.Way] = []
	var current: PackedInt64Array = [way.nodes[0]]
	var travelled: float = 0.0
	var next: int = 0
	var on_bridge: bool = false
	for index: int in range(1, way.nodes.size()):
		var from: Vector2 = _extract.positions[way.nodes[index - 1]]
		var to: Vector2 = _extract.positions[way.nodes[index]]
		var length: float = from.distance_to(to)
		while next < borders.size() and borders[next] < travelled + length:
			var node: int = _node_along(way.nodes[index - 1], way.nodes[index], borders[next] - travelled)
			if node != current[-1]:
				current.append(node)
			if current.size() > 1:
				result.append(_copy_way(way, current, on_bridge))
			current = [node]
			on_bridge = not on_bridge
			next += 1
		travelled += length
		if way.nodes[index] != current[-1]:
			current.append(way.nodes[index])
	result.append(_copy_way(way, current, on_bridge))
	return result


## Neuer Knoten [param along] Meter hinter [param from], dicht an einem der beiden aber dieser selbst.
func _node_along(from: int, to: int, along: float) -> int:
	const SNAP: float = 0.5
	var a: Vector2 = _extract.positions[from]
	var b: Vector2 = _extract.positions[to]
	var length: float = a.distance_to(b)
	if along < SNAP:
		return from
	if along > length - SNAP:
		return to
	return _extract.add_node(a.lerp(b, along / length))


static func _copy_way(
	way: OsmExtract.Way, nodes: PackedInt64Array, on_bridge: bool
) -> OsmExtract.Way:
	var copy: OsmExtract.Way = OsmExtract.Way.new()
	copy.id = way.id
	copy.nodes = nodes
	copy.tags = way.tags.duplicate()
	if on_bridge:
		copy.tags["bridge"] = "yes"
		copy.tags["layer"] = str(way.tag("layer").to_int() + 1)
	return copy
