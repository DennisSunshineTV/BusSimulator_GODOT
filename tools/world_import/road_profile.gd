class_name RoadProfile
extends RefCounted
## Höhenverlauf aller Straßen als Netz von Stützpunkten: glättet das Gelände, spannt Brücken,
## hält lichte Höhen ein und begrenzt Steigungen. An Einmündungen gibt die durchgehende Straße
## die Höhe vor; einmündende laufen neben ihr eben an und steigen erst danach.


## Straße, die über einer anderen liegt.
class Crossing:
	extends RefCounted
	var upper: PackedInt32Array
	var lower: PackedInt32Array
	var clearance: float
	## Anteil des Höhenausgleichs, den die obere Straße trägt.
	var upper_share: float

	func _init(p_upper: PackedInt32Array, p_lower: PackedInt32Array, p_clearance: float) -> void:
		upper = p_upper
		lower = p_lower
		clearance = p_clearance

	## Die unwichtigere Straße weicht weiter aus: Feldwege tauchen unter der Hauptstraße ab oder
	## führen über sie hinweg.
	func share_by_rank(upper_rank: float, lower_rank: float) -> void:
		upper_share = clampf(0.5 + (upper_rank - lower_rank) * 0.12, 0.15, 0.85)


## Verbindung zweier Stützpunkte.
class Link:
	extends RefCounted
	var from: int
	var to: int
	var length: float
	var half_width: float
	var road_class: WorldTypes.RoadClass
	var rank: float
	## Ob die Verbindung an diesem Ende in eine durchgehende Straße mündet.
	var joins_from: bool = false
	var joins_to: bool = false

	func other(sample: int) -> int:
		return to if sample == from else from


## Einmündung einer Straße in eine durchgehende.
class Entry:
	extends RefCounted
	var node: int
	## Nachbarpunkte auf der durchgehenden Straße.
	var before: int
	var after: int
	var link: Link
	## So weit seitlich liegen beide Straßen noch übereinander.
	var least: float
	## Bis zu diesem seitlichen Abstand gehört die Fläche zur Kreuzung.
	var zone: float
	## So weit reicht die ebene Fläche höchstens in die einmündende Straße.
	var longest: float


const _SMOOTHING_PASSES: int = 120
const _CROSSING_ROUNDS: int = 10
const _RAMP_PER_METER: float = 30.0
const _MAX_GRADIENTS: Dictionary[WorldTypes.RoadClass, float] = {
	WorldTypes.RoadClass.MOTORWAY: 0.06,
	WorldTypes.RoadClass.LINK: 0.08,
	WorldTypes.RoadClass.MAIN: 0.1,
	WorldTypes.RoadClass.MINOR: 0.12,
	WorldTypes.RoadClass.LOCAL: 0.17,
	WorldTypes.RoadClass.LIVING: 0.17,
	WorldTypes.RoadClass.SERVICE: 0.2,
}
## Wege dürfen steiler einmünden, als sie sonst verlaufen.
const _PATH_GRADIENT: float = 0.25
## Wie stark einmündende Straßen den Knoten einer durchgehenden mitziehen.
const _EQUAL_SHARE: float = 0.12
const _MINOR_SHARE: float = 0.01
## Gefälle quer zur durchgehenden Straße innerhalb der Kreuzung.
const _CROSS_FALL: float = 0.012

var positions: PackedVector2Array = []
var heights: PackedFloat32Array = []

var _targets: PackedFloat32Array = []
## Wie eng ein Stützpunkt dem Gelände folgt; 0 auf Brücken.
var _pulls: PackedFloat32Array = []
var _links: Array[Array] = []
var _all_links: Array[Link] = []
var _entries: Array[Entry] = []
## 1 für Stützpunkte, die in der ebenen Fläche einer Kreuzung liegen. Sie folgen allein der
## durchgehenden Straße; der Rest der einmündenden gleicht sich ihnen an.
var _held: PackedByteArray = []
## Nachbarn aller Stützpunkte hintereinander, ab [member _first] je Punkt, mit ihrem Gewicht im
## Mittel; die Summe je Punkt ist 1.
var _neighbors: PackedInt32Array = []
var _shares: PackedFloat32Array = []
var _first: PackedInt32Array = [0]


func add_sample(position: Vector2, height: float, segment: RoadSegment) -> int:
	positions.append(position)
	heights.append(height)
	_targets.append(height)
	_pulls.append(0.0 if segment.bridge else _pull_of(segment))
	_links.append([])
	return positions.size() - 1


func connect_samples(from: int, to: int, segment: RoadSegment) -> void:
	var link: Link = Link.new()
	link.from = from
	link.to = to
	link.length = positions[from].distance_to(positions[to])
	link.half_width = segment.width * 0.5
	link.road_class = segment.road_class
	link.rank = segment.rank()
	_links[from].append(link)
	_links[to].append(link)
	_all_links.append(link)


## Ob ein Stützpunkt auf einer Brücke liegt.
func is_lifted(sample: int) -> bool:
	return _pulls[sample] == 0.0


func links_at(sample: int) -> Array[Link]:
	var links: Array[Link] = []
	links.assign(_links[sample])
	return links


## Gewicht der [param number]-ten Verbindung im Mittel eines Stützpunkts.
func share_of(sample: int, number: int) -> float:
	return _shares[_first[sample] + number]


## Wie eng die Straße dem Gelände folgt. Schnelle Straßen liegen auf Dämmen und in Einschnitten,
## im Ort müssen die Grundstücke anschließen.
static func _pull_of(segment: RoadSegment) -> float:
	match segment.road_class:
		WorldTypes.RoadClass.MOTORWAY, WorldTypes.RoadClass.LINK:
			return 0.005
		WorldTypes.RoadClass.MAIN, WorldTypes.RoadClass.MINOR:
			return 0.03 if segment.in_town else 0.008
		WorldTypes.RoadClass.TRACK, WorldTypes.RoadClass.PATH, WorldTypes.RoadClass.STEPS:
			return 0.15
	return 0.06


static func _gradient_of(road_class: WorldTypes.RoadClass) -> float:
	return _MAX_GRADIENTS.get(road_class, _PATH_GRADIENT)


func solve(crossings: Array[Crossing]) -> void:
	_held.resize(positions.size())
	for sample: int in positions.size():
		_weigh(sample)
	for entry: Entry in _entries:
		entry.longest = _zone_length(entry)
	_loosen_short_legs()
	var bridges: BridgeSpans = BridgeSpans.create(self)
	bridges.stretch(heights)
	_relax(_SMOOTHING_PASSES)
	bridges.stretch(heights)
	_level_entries()
	var limiter: GradientLimiter = _create_limiter()
	for round_index: int in _CROSSING_ROUNDS:
		for crossing: Crossing in crossings:
			var gap: float = heights[crossing.upper[0]] - heights[crossing.lower[0]]
			var missing: float = crossing.clearance - gap
			if missing > 0.0:
				_shift(crossing.upper, missing * crossing.upper_share)
				_shift(crossing.lower, missing * (crossing.upper_share - 1.0))
		if round_index < _CROSSING_ROUNDS - 1:
			_relax(6)
		limiter.limit(heights)
		_level_entries()
	_round_off()
	_level_entries()


## Rundet Kuppen und Wannen aus, damit schnelle Straßen keine Knicke haben.
func _round_off() -> void:
	const PASSES: int = 36
	const MAJOR: float = 1.0
	const MINOR: float = 0.2
	var strengths: PackedFloat32Array = []
	strengths.resize(heights.size())
	for link: Link in _all_links:
		var strength: float = MAJOR if link.road_class <= WorldTypes.RoadClass.MINOR else MINOR
		strengths[link.from] = maxf(strengths[link.from], strength)
		strengths[link.to] = maxf(strengths[link.to], strength)
	for _pass: int in PASSES:
		var before: PackedFloat32Array = heights.duplicate()
		for sample: int in heights.size():
			if _first[sample + 1] - _first[sample] < 2 or _held[sample] == 1:
				continue
			var mean: float = 0.0
			for index: int in range(_first[sample], _first[sample + 1]):
				mean += before[_neighbors[index]] * _shares[index]
			heights[sample] = lerpf(before[sample], mean, strengths[sample] * 0.5)


func _level_entries() -> void:
	for entry: Entry in _entries:
		_level(entry)


## Bestimmt, welche Nachbarn die Höhe eines Stützpunkts prägen.
func _weigh(sample: int) -> void:
	var links: Array[Link] = links_at(sample)
	var through: Array[Link] = _find_through(sample, links)
	var lowest: float = INF
	if not through.is_empty():
		lowest = maxf(through[0].rank, through[1].rank)
	var total: float = 0.0
	for link: Link in links:
		var share: float = 1.0 / maxf(link.length, 0.5)
		if not through.is_empty() and link not in through:
			share *= _EQUAL_SHARE if link.rank <= lowest else _MINOR_SHARE
			_add_entry(sample, through, link)
		_neighbors.append(link.other(sample))
		_shares.append(share)
		total += share
	for index: int in range(_first[-1], _shares.size()):
		_shares[index] /= total
	_first.append(_shares.size())


## Das wichtigste und zugleich gestreckteste Paar an einer Kreuzung.
func _find_through(sample: int, links: Array[Link]) -> Array[Link]:
	const BEND_COST: float = 1.5
	var result: Array[Link] = []
	if links.size() < 3:
		return result
	var best: float = INF
	for first: int in links.size():
		for second: int in range(first + 1, links.size()):
			var a: Vector2 = positions[sample] - positions[links[first].other(sample)]
			var b: Vector2 = positions[links[second].other(sample)] - positions[sample]
			var cost: float = (
				links[first].rank + links[second].rank + absf(a.angle_to(b)) * BEND_COST
			)
			if cost < best:
				best = cost
				result = [links[first], links[second]]
	return result


func _add_entry(sample: int, through: Array[Link], link: Link) -> void:
	const CORNERS: Dictionary[WorldTypes.RoadClass, float] = {
		WorldTypes.RoadClass.SERVICE: 3.5, WorldTypes.RoadClass.LOCAL: 6.0,
		WorldTypes.RoadClass.LIVING: 6.0, WorldTypes.RoadClass.TRACK: 1.5,
		WorldTypes.RoadClass.PATH: 1.0, WorldTypes.RoadClass.STEPS: 1.0,
	}
	var entry: Entry = Entry.new()
	entry.node = sample
	entry.before = through[0].other(sample)
	entry.after = through[1].other(sample)
	entry.link = link
	var half: float = maxf(through[0].half_width, through[1].half_width)
	entry.least = half + link.half_width
	entry.zone = half + CORNERS.get(link.road_class, 9.0)
	_entries.append(entry)
	if link.from == sample:
		link.joins_from = true
	else:
		link.joins_to = true


## Endet die einmündende Straße bald an der nächsten Kreuzung, bleibt dazwischen Platz für den
## Höhenunterschied.
func _zone_length(entry: Entry) -> float:
	const LONGEST: float = 32.0
	const SHARE: float = 0.2
	var link: Link = entry.link
	var here: int = link.other(entry.node)
	var length: float = link.length
	while _links[here].size() == 2 and length * SHARE < LONGEST:
		link = _links[here][1] if _links[here][0] == link else _links[here][0]
		here = link.other(here)
		length += link.length
	return minf(length * SHARE, LONGEST) if _links[here].size() > 2 else LONGEST


## Legt eine Einmündung in die Ebene der durchgehenden Straße und rampt sie dahinter an.
func _level(entry: Entry) -> void:
	const FARTHEST: float = 400.0
	const LONGEST_OVERLAP: float = 32.0
	const RAMP: float = 7.0
	var origin: Vector2 = positions[entry.node]
	var span: Vector2 = positions[entry.after] - positions[entry.before]
	var along: Vector2 = span.normalized()
	var slope: float = (heights[entry.after] - heights[entry.before]) / maxf(span.length(), 1.0)
	var gradient: float = _gradient_of(entry.link.road_class)
	var link: Link = entry.link
	var here: int = link.other(entry.node)
	var travelled: float = link.length
	while travelled < FARTHEST and _links[here].size() == 2 and _pulls[here] > 0.0:
		var offset: Vector2 = positions[here] - origin
		var beside: float = absf(offset.cross(along))
		var beyond: float = maxf(maxf(beside - entry.zone, travelled - entry.longest), 0.0)
		if beside < entry.least and travelled < LONGEST_OVERLAP:
			beyond = 0.0
		var room: float = _CROSS_FALL * minf(beside, entry.zone)
		if beyond == 0.0:
			_held[here] = 1
		if beyond < RAMP:
			room += gradient * beyond * beyond / (2.0 * RAMP)
		else:
			room += gradient * (beyond - RAMP * 0.5)
		var plane: float = heights[entry.node] + slope * offset.dot(along)
		var height: float = clampf(heights[here], plane - room, plane + room)
		if beyond > RAMP and is_equal_approx(height, heights[here]):
			return
		heights[here] = height
		link = _links[here][1] if _links[here][0] == link else _links[here][0]
		here = link.other(here)
		travelled += link.length


## Kurze Stücke zwischen zwei Kreuzungen, etwa die Äste an Verkehrsinseln, folgen kaum dem
## Gelände. Sie vermitteln zwischen den Höhen der Straßen, die sie verbinden.
func _loosen_short_legs() -> void:
	const LONGEST: float = 60.0
	const SHARE: float = 0.1
	var loose: Dictionary[int, bool] = {}
	for sample: int in positions.size():
		if _links[sample].size() < 3:
			continue
		var legs: int = 0
		for link: Link in _links[sample]:
			var passed: PackedInt32Array = []
			var here: int = link.other(sample)
			var length: float = link.length
			var next: Link = link
			while _links[here].size() == 2 and length < LONGEST:
				passed.append(here)
				next = _links[here][1] if _links[here][0] == next else _links[here][0]
				here = next.other(here)
				length += next.length
			if _links[here].size() < 3 or length > LONGEST or link.road_class > WorldTypes.RoadClass.SERVICE:
				continue
			legs += 1
			for number: int in passed:
				loose[number] = true
		if legs > 1:
			loose[sample] = true
	for sample: int in loose:
		_pulls[sample] *= SHARE


func _relax(passes: int) -> void:
	for _pass: int in passes:
		var index: int = 0
		for sample: int in heights.size():
			var last: int = _first[sample + 1]
			if index == last or _held[sample] == 1:
				index = last
				continue
			var mean: float = 0.0
			while index < last:
				mean += heights[_neighbors[index]] * _shares[index]
				index += 1
			heights[sample] = mean + (_targets[sample] - mean) * _pulls[sample]


## An Einmündungen gibt nur die einmündende Straße nach, und zwar außerhalb der ebenen Fläche.
func _create_limiter() -> GradientLimiter:
	var limiter: GradientLimiter = GradientLimiter.new(positions.size())
	for link: Link in _all_links:
		if _MAX_GRADIENTS.has(link.road_class):
			limiter.add(
				link.from, link.to, _MAX_GRADIENTS[link.road_class] * link.length,
				link.joins_from or _held[link.from] == 1, link.joins_to or _held[link.to] == 1
			)
	return limiter


## Hebt die Umgebung eines Punkts entlang der Straßen mit sanfter Rampe.
func _shift(origin: PackedInt32Array, amount: float) -> void:
	var radius: float = clampf(absf(amount) * _RAMP_PER_METER, 90.0, 250.0)
	var distances: Dictionary[int, float] = {}
	var open: Array[int] = []
	for sample: int in origin:
		distances[sample] = 0.0
		open.append(sample)
	while not open.is_empty():
		var current: int = open.pop_front()
		for index: int in range(_first[current], _first[current + 1]):
			var next: int = _neighbors[index]
			var distance: float = distances[current] + positions[current].distance_to(positions[next])
			if distance < radius and distance < distances.get(next, INF):
				distances[next] = distance
				open.append(next)
	for sample: int in distances:
		var lift: float = amount * (0.5 + 0.5 * cos(PI * distances[sample] / radius))
		heights[sample] += lift
		# Sonst zöge das Gelände die Straße beim Glätten wieder zurück.
		_targets[sample] += lift
