class_name RoadProfile
extends RefCounted
## Höhenverlauf aller Straßen als Netz von Stützpunkten: glättet das Gelände, spannt Brücken,
## hält lichte Höhen ein und begrenzt Steigungen. Einmündungen gleicht [RoadEntries] an,
## nebeneinander verlaufende Straßen [RoadNeighbors].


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


const _SMOOTHING_PASSES: int = 120
const _CROSSING_ROUNDS: int = 10
const _ROUNDING_ROUNDS: int = 16
const _CLOSING_ROUNDS: int = 8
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

var positions: PackedVector2Array = []
var heights: PackedFloat32Array = []
## Verbindungen je Stützpunkt.
var links: Array[Array] = []
## 1 für Stützpunkte, die in der ebenen Fläche einer Kreuzung oder dicht neben einer wichtigeren
## Straße liegen. Sie folgen allein dieser; der Rest ihrer Straße gleicht sich ihnen an.
var held: PackedByteArray = []
## Nachbarpunkte auf der durchgehenden Straße je Kreuzung.
var through: Dictionary[int, PackedInt32Array] = {}
## Stützpunkte, an denen zwei Abschnitte ohne Kreuzung aneinanderstoßen. Knicke innerhalb der
## Abschnitte rundet später [RoadGeometry] aus, diese hier nicht.
var seams: PackedInt32Array = []

var _targets: PackedFloat32Array = []
## Wie eng ein Stützpunkt dem Gelände folgt; 0 auf Brücken.
var _pulls: PackedFloat32Array = []
var _all_links: Array[Link] = []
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
	links.append([])
	return positions.size() - 1


func connect_samples(from: int, to: int, segment: RoadSegment) -> void:
	var link: Link = Link.new()
	link.from = from
	link.to = to
	link.length = positions[from].distance_to(positions[to])
	link.half_width = segment.width * 0.5
	link.road_class = segment.road_class
	link.rank = segment.rank()
	links[from].append(link)
	links[to].append(link)
	_all_links.append(link)


## Ob ein Stützpunkt auf einer Brücke liegt.
func is_lifted(sample: int) -> bool:
	return _pulls[sample] == 0.0


func links_at(sample: int) -> Array[Link]:
	var result: Array[Link] = []
	result.assign(links[sample])
	return result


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


## Ob die Straße vom Stützpunkt [param sample] nach [param next] dort die durchgehende ist.
func runs_through(sample: int, next: int) -> bool:
	return not through.has(sample) or next in through[sample]


## Größte Steigung einer Straßenart.
static func gradient_of(road_class: WorldTypes.RoadClass) -> float:
	return _MAX_GRADIENTS.get(road_class, _PATH_GRADIENT)


func solve(all_crossings: Array[Crossing]) -> void:
	held.resize(positions.size())
	var crossings: Array[Crossing] = all_crossings.filter(_can_part)
	var entries: RoadEntries = RoadEntries.new(self)
	for sample: int in positions.size():
		_weigh(sample, entries)
	entries.trace()
	_loosen_short_legs()
	var bridges: BridgeSpans = BridgeSpans.create(self)
	bridges.stretch(heights)
	_relax(_SMOOTHING_PASSES)
	bridges.stretch(heights)
	entries.hold()
	entries.level()
	var neighbors: RoadNeighbors = RoadNeighbors.find(self, _all_links, crossings)
	neighbors.level()
	var limiter: GradientLimiter = _create_limiter()
	for round_index: int in _CROSSING_ROUNDS:
		_part(crossings)
		if round_index < _CROSSING_ROUNDS - 1:
			_relax(6)
		limiter.limit(heights)
		entries.level()
		neighbors.level()
	# Abwechselnd, damit die Straßen auch neben ihren Nachbarn ohne Knick verlaufen. Zum Schluss
	# wiegt die ruhige Linie schwerer als der letzte Zentimeter zwischen gleich wichtigen Straßen.
	for round_index: int in _ROUNDING_ROUNDS:
		_round_off()
		_part(crossings)
		limiter.limit(heights)
		entries.level()
		neighbors.level(1.0 - (round_index + 1.0) / _ROUNDING_ROUNDS)
	# Wo eine lichte Höhe nur eine von zwei benachbarten Fahrbahnen hebt, zieht die andere nach.
	for _round: int in _CLOSING_ROUNDS:
		if neighbors.close_steps() == 0:
			break
		limiter.limit(heights)
		entries.level()
		neighbors.level(0.0)
	RoadIroner.iron(self)


## Ob zwei Straßen bis zu ihrer Kreuzung auf verschiedene Höhen kommen können. Treppen dicht neben
## einem Steg hängen dafür zu eng mit ihm zusammen.
func _can_part(crossing: Crossing) -> bool:
	const CLOSEST: float = 14.0
	for sample: int in _reach_from(crossing.upper, CLOSEST):
		if sample in crossing.lower:
			return false
	return true


## Hebt und senkt Straßen, die sich auf verschiedenen Höhen kreuzen, bis genug Platz dazwischen ist.
func _part(crossings: Array[Crossing]) -> void:
	for crossing: Crossing in crossings:
		var gap: float = heights[crossing.upper[0]] - heights[crossing.lower[0]]
		var missing: float = crossing.clearance - gap
		if missing > 0.0:
			_shift(crossing.upper, missing * crossing.upper_share)
			_shift(crossing.lower, missing * (crossing.upper_share - 1.0))


## Rundet Kuppen und Wannen aus, damit schnelle Straßen keine Knicke haben.
func _round_off() -> void:
	const PASSES: int = 6
	const MAJOR: float = 1.0
	const MINOR: float = 0.2
	var strengths: PackedFloat32Array = []
	strengths.resize(heights.size())
	for link: Link in _all_links:
		var strength: float = MAJOR if link.road_class <= WorldTypes.RoadClass.MINOR else MINOR
		strengths[link.from] = maxf(strengths[link.from], strength)
		strengths[link.to] = maxf(strengths[link.to], strength)
	for sample: int in seams:
		strengths[sample] = MAJOR
	for _pass: int in PASSES:
		var before: PackedFloat32Array = heights.duplicate()
		for sample: int in heights.size():
			if _first[sample + 1] - _first[sample] < 2:
				continue
			var mean: float = 0.0
			for index: int in range(_first[sample], _first[sample + 1]):
				mean += before[_neighbors[index]] * _shares[index]
			heights[sample] = lerpf(before[sample], mean, strengths[sample] * 0.5)


## Bestimmt, welche Nachbarn die Höhe eines Stützpunkts prägen.
func _weigh(sample: int, entries: RoadEntries) -> void:
	var near: Array[Link] = links_at(sample)
	var main: Array[Link] = entries.find_through(sample, near)
	var lowest: float = INF
	if not main.is_empty():
		lowest = maxf(main[0].rank, main[1].rank)
		through[sample] = PackedInt32Array([main[0].other(sample), main[1].other(sample)])
	var total: float = 0.0
	for link: Link in near:
		var share: float = 1.0 / maxf(link.length, 0.5)
		if not main.is_empty() and link not in main:
			share *= _EQUAL_SHARE if link.rank <= lowest else _MINOR_SHARE
			entries.add(sample, main, link)
		_neighbors.append(link.other(sample))
		_shares.append(share)
		total += share
	for index: int in range(_first[-1], _shares.size()):
		_shares[index] /= total
	_first.append(_shares.size())


## Kurze Stücke zwischen zwei Kreuzungen, etwa die Äste an Verkehrsinseln, folgen kaum dem
## Gelände. Sie vermitteln zwischen den Höhen der Straßen, die sie verbinden.
func _loosen_short_legs() -> void:
	const LONGEST: float = 60.0
	const SHARE: float = 0.1
	var loose: Dictionary[int, bool] = {}
	for sample: int in positions.size():
		if links[sample].size() < 3:
			continue
		var legs: int = 0
		for link: Link in links[sample]:
			var passed: PackedInt32Array = []
			var here: int = link.other(sample)
			var length: float = link.length
			var next: Link = link
			while links[here].size() == 2 and length < LONGEST:
				passed.append(here)
				next = links[here][1] if links[here][0] == next else links[here][0]
				here = next.other(here)
				length += next.length
			if links[here].size() < 3 or length > LONGEST or link.road_class > WorldTypes.RoadClass.SERVICE:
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
			if index == last or held[sample] == 1:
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
				link.joins_from or held[link.from] == 1, link.joins_to or held[link.to] == 1
			)
	return limiter


## Hebt die Umgebung eines Punkts entlang der Straßen mit sanfter Rampe.
func _shift(origin: PackedInt32Array, amount: float) -> void:
	var radius: float = clampf(absf(amount) * _RAMP_PER_METER, 90.0, 250.0)
	var distances: Dictionary[int, float] = _reach_from(origin, radius)
	for sample: int in distances:
		var lift: float = amount * (0.5 + 0.5 * cos(PI * distances[sample] / radius))
		heights[sample] += lift
		# Sonst zöge das Gelände die Straße beim Glätten wieder zurück.
		_targets[sample] += lift


## Entfernung aller Stützpunkte, die von [param origin] aus auf Straßen näher als [param radius] liegen.
func _reach_from(origin: PackedInt32Array, radius: float) -> Dictionary[int, float]:
	var distances: Dictionary[int, float] = {}
	var open: Array[int] = []
	for sample: int in origin:
		distances[sample] = 0.0
		open.append(sample)
	while not open.is_empty():
		var current: int = open.pop_front()
		for link: Link in links_at(current):
			var next: int = link.other(current)
			var distance: float = distances[current] + link.length
			if distance < radius and distance < distances.get(next, INF):
				distances[next] = distance
				open.append(next)
	return distances
