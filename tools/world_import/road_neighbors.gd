class_name RoadNeighbors
extends RefCounted
## Nebeneinander verlaufende Straßen im Höhenverlauf: Auffahrten gleiten eben auf die Autobahn,
## Radwege begleiten die Landstraße. Je größer die Lücke, desto mehr Höhenunterschied trägt die
## Böschung dazwischen.


## Stützpunkt neben einer anderen Straße.
class Pair:
	extends RefCounted
	var sample: int
	## Verbindung der anderen Straße und der Fußpunkt zwischen ihren Enden.
	var from: int
	var to: int
	var share: float
	## Größter Höhenunterschied.
	var room: float
	## Rang der anderen Straße.
	var rank: float
	## Ob beide gleich wichtig sind und einander entgegenkommen; sonst gibt nur diese nach.
	var is_mutual: bool


## Alle Paare, deren andere Straße denselben Rang hat.
class Group:
	extends RefCounted
	var mutual: Array[Pair] = []
	var followers: Array[Pair] = []


## Weiter auseinander hat jede Straße ihre eigene Höhe.
const _REACH: float = 8.0
## Bis zu dieser Lücke liegen beide Fahrbahnen auf einer Höhe; Rampen werden später noch breiter.
const _LEVEL_GAP: float = 2.0
## So viel tiefer liegt dort die weniger wichtige, damit ihre Kante nirgends hervorschaut.
const _BELOW: float = 0.012
const _WIDEST_HALF: float = 8.0
## So sehr muss die andere Straße in gleicher Richtung verlaufen, als Kosinus des Winkels.
const _LEAST_ALONG: float = 0.7
## So weit im Umkreis zählt, ob sich zwei Straßen auf verschiedenen Höhen kreuzen.
const _CROSSING_REACH: float = 110.0

var _profile: RoadProfile
var _links: Array[RoadProfile.Link] = []
var _edges: EdgeIndex = EdgeIndex.new()
## Kreuzungen je Stützpunkt, ab 1 gezählt; negativ, wo er zur unteren Straße gehört.
var _crossings_at: Dictionary[int, PackedInt32Array] = {}
var _crossing_places: PackedVector2Array = []
## Paare je Rang, die wichtigsten zuerst.
var _groups: Array[Group] = []


## Sucht alle Stellen, an denen Straßen nebeneinander verlaufen. Die Höhen müssen schon ungefähr
## stimmen: Eine Straße im Tal folgt der Brücke neben ihr nicht.
static func find(
	profile: RoadProfile, links: Array[RoadProfile.Link], crossings: Array[RoadProfile.Crossing]
) -> RoadNeighbors:
	var neighbors: RoadNeighbors = RoadNeighbors.new()
	neighbors._profile = profile
	neighbors._links = links
	for number: int in links.size():
		neighbors._edges.add(profile.positions[links[number].from], profile.positions[links[number].to], number)
	for crossing: RoadProfile.Crossing in crossings:
		neighbors._note_crossing(crossing)
	neighbors._search()
	return neighbors


## Gleicht alle Paare aus, die wichtigsten Straßen zuerst. Mit kleinerem [param eagerness] kommen
## sich gleich wichtige Straßen nur noch ein Stück entgegen.
func level(eagerness: float = 1.0) -> void:
	var heights: PackedFloat32Array = _profile.heights
	for group: Group in _groups:
		_meet(heights, group.mutual, eagerness)
		for pair: Pair in group.followers:
			var beside: float = lerpf(heights[pair.from], heights[pair.to], pair.share)
			heights[pair.sample] = (
				beside - _BELOW if pair.room == 0.0
				else clampf(heights[pair.sample], beside - pair.room, beside + pair.room)
			)


## Hebt zum Schluss die tiefere von zwei gleich wichtigen Fahrbahnen an, wo zwischen ihnen noch eine
## Stufe steht. Liefert die Zahl der angehobenen Punkte.
func close_steps() -> int:
	const STEP: float = 0.25
	var heights: PackedFloat32Array = _profile.heights
	var raised: Dictionary[int, float] = {}
	for group: Group in _groups:
		for pair: Pair in group.mutual:
			var beside: float = lerpf(heights[pair.from], heights[pair.to], pair.share)
			if beside - heights[pair.sample] > pair.room + STEP:
				raised[pair.sample] = maxf(raised.get(pair.sample, heights[pair.sample]) as float, beside - pair.room)
	for sample: int in raised:
		heights[sample] = raised[sample]
	return raised.size()


## Gleich wichtige Straßen kommen einander entgegen. Alle gehen von den Höhen davor aus; der Reihe
## nach zögen sich die Fahrbahnen Punkt für Punkt hin und her und bekämen Wellen.
static func _meet(heights: PackedFloat32Array, pairs: Array[Pair], eagerness: float) -> void:
	const PASSES: int = 4
	for _pass: int in PASSES:
		var shifts: Dictionary[int, Vector2] = {}
		for pair: Pair in pairs:
			var difference: float = (
				heights[pair.sample] - lerpf(heights[pair.from], heights[pair.to], pair.share)
			)
			var excess: float = maxf(absf(difference) - pair.room, 0.0)
			var known: Vector2 = shifts.get(pair.sample, Vector2.ZERO)
			shifts[pair.sample] = known + Vector2(-0.5 * eagerness * signf(difference) * excess, 1.0)
		for sample: int in shifts:
			heights[sample] += shifts[sample].x / shifts[sample].y


func _note_crossing(crossing: RoadProfile.Crossing) -> void:
	_crossing_places.append(_profile.positions[crossing.upper[0]])
	var number: int = _crossing_places.size()
	for sample: int in crossing.upper:
		_mark_crossing(sample, number)
	for sample: int in crossing.lower:
		_mark_crossing(sample, -number)


func _mark_crossing(sample: int, number: int) -> void:
	if not _crossings_at.has(sample):
		_crossings_at[sample] = PackedInt32Array()
	_crossings_at[sample].append(number)


func _search() -> void:
	var found: Array[Array] = []
	found.resize(_profile.positions.size())
	var search: Callable = func(sample: int) -> void: found[sample] = _pairs_at(sample)
	WorkerThreadPool.wait_for_group_task_completion(
		WorkerThreadPool.add_group_task(search, found.size())
	)
	var groups: Dictionary[float, Group] = {}
	for pairs: Array in found:
		for pair: Pair in pairs:
			if not groups.has(pair.rank):
				groups[pair.rank] = Group.new()
			if pair.is_mutual:
				groups[pair.rank].mutual.append(pair)
			else:
				groups[pair.rank].followers.append(pair)
			if pair.room == 0.0:
				_profile.held[pair.sample] = 1
	var ranks: Array[float] = groups.keys()
	ranks.sort()
	for rank: float in ranks:
		# Folgt eine Straße mehreren, hat die engste Vorgabe das letzte Wort.
		groups[rank].followers.sort_custom(func(a: Pair, b: Pair) -> bool: return a.room > b.room)
		_groups.append(groups[rank])


## Alle wichtigeren oder gleich wichtigen Straßen neben einem Stützpunkt, jede nur mit ihrem
## nächsten Fußpunkt: Ein zweiter weiter vorn läge im Gefälle auf anderer Höhe.
func _pairs_at(sample: int) -> Array[Pair]:
	const APART: float = 2.5
	var result: Array[Pair] = []
	var own: Array[RoadProfile.Link] = _profile.links_at(sample)
	var rank: float = INF
	var half: float = 0.0
	for link: RoadProfile.Link in own:
		# Treppen überwinden gerade den Höhenunterschied neben der Straße.
		if link.road_class == WorldTypes.RoadClass.STEPS:
			return result
		rank = minf(rank, link.rank)
		half = maxf(half, link.half_width)
	var place: Vector2 = _profile.positions[sample]
	var candidates: Array[Pair] = []
	var distances: Dictionary[Pair, float] = {}
	for edge: int in _edges.near(place, _REACH + half + _WIDEST_HALF):
		var link: RoadProfile.Link = _links[_edges.owners[edge]]
		if link.rank > rank or not WorldTypes.is_drivable(link.road_class) or link.from == sample or link.to == sample:
			continue
		var foot: Vector2 = Geometry2D.get_closest_point_to_segment(place, _edges.starts[edge], _edges.ends[edge])
		var gap: float = foot.distance_to(place) - half - link.half_width
		var along: float = _share_along(sample, own, link, foot)
		if gap > _REACH or along < _LEAST_ALONG:
			continue
		var pair: Pair = Pair.new()
		pair.sample = sample
		pair.from = link.from
		pair.to = link.to
		pair.share = _edges.starts[edge].distance_to(foot) / maxf(link.length, 0.001)
		pair.rank = link.rank
		pair.is_mutual = is_equal_approx(link.rank, rank)
		pair.room = _room_at(gap, pair.is_mutual) + _room_to_turn(along)
		distances[pair] = foot.distance_to(place)
		candidates.append(pair)
	candidates.sort_custom(func(a: Pair, b: Pair) -> bool: return distances[a] < distances[b])
	for pair: Pair in candidates:
		var foot: Vector2 = _foot_of(pair)
		var is_new: bool = true
		for other: Pair in result:
			var along: Vector2 = _profile.positions[other.to] - _profile.positions[other.from]
			is_new = is_new and absf((foot - _foot_of(other)).cross(along.normalized())) > APART
		if is_new:
			pair.room += _room_to_part(pair)
			result.append(pair)
	return result


func _foot_of(pair: Pair) -> Vector2:
	return _profile.positions[pair.from].lerp(_profile.positions[pair.to], pair.share)


## Wie sehr eine Verbindung neben dem Stützpunkt in gleicher Richtung verläuft: Kosinus des Winkels;
## 0, wenn sie nicht seitlich liegt.
func _share_along(
	sample: int, own: Array[RoadProfile.Link], link: RoadProfile.Link, foot: Vector2
) -> float:
	const ASIDE: float = 0.35
	const TOUCHING: float = 1.0
	var place: Vector2 = _profile.positions[sample]
	var heading: Vector2 = (_profile.positions[link.to] - _profile.positions[link.from]).normalized()
	var offset: Vector2 = foot - place
	if offset.length() > TOUCHING and absf(offset.normalized().dot(heading)) > ASIDE:
		return 0.0
	var best: float = 0.0
	for other: RoadProfile.Link in own:
		var along: Vector2 = (_profile.positions[other.to] - _profile.positions[other.from]).normalized()
		best = maxf(best, absf(along.dot(heading)))
	return best


## Höhenunterschied, den die Böschung in einer Lücke trägt. Er bleibt unter dem Bankett, damit
## keine der beiden Fahrbahnen davon bedeckt wird, und wächst weiter außen rasch.
static func _room_at(gap: float, is_mutual: bool) -> float:
	const LEAST: float = 0.02
	const SLOPE: float = 0.28
	const BANK_FROM: float = 4.0
	const BANK_SLOPE: float = 0.5
	if gap <= _LEVEL_GAP:
		return LEAST if is_mutual else 0.0
	var beyond: float = maxf(gap - BANK_FROM, 0.0)
	return LEAST + (gap - _LEVEL_GAP) * SLOPE + beyond * BANK_SLOPE + beyond * beyond * 0.4


## Zusätzlicher Höhenunterschied, wo eine Straße erst in die Richtung der anderen einschwenkt. Ohne
## ihn begänne der Ausgleich mitten in der Kurve mit einer Stufe.
static func _room_to_turn(along: float) -> float:
	const PARALLEL: float = 0.88
	const ROOM: float = 0.6
	return ROOM * (1.0 - smoothstep(_LEAST_ALONG, PARALLEL, along))


## Zusätzlicher Höhenunterschied, wo eine Straße bald über der anderen liegt: Bis dahin laufen beide
## mit der Steigung einer Rampe auseinander.
func _room_to_part(pair: Pair) -> float:
	const HIGHEST: float = 2.0
	const GRADIENT: float = 0.06
	if _profile.is_lifted(pair.sample) != (_profile.is_lifted(pair.from) or _profile.is_lifted(pair.to)):
		var beside: float = lerpf(_profile.heights[pair.from], _profile.heights[pair.to], pair.share)
		if absf(_profile.heights[pair.sample] - beside) > HIGHEST:
			return INF
	var place: Vector2 = _profile.positions[pair.sample]
	var is_near: bool = false
	for crossing: Vector2 in _crossing_places:
		if crossing.distance_squared_to(place) < _CROSSING_REACH * _CROSSING_REACH:
			is_near = true
			break
	if not is_near:
		return 0.0
	var own: Dictionary[int, float] = _crossings_from(pair.sample)
	var others: Dictionary[int, float] = _crossings_from(pair.from)
	var nearest: float = _CROSSING_REACH
	for number: int in others:
		if own.has(-number):
			nearest = minf(nearest, maxf(own[-number], others[number]))
	return (_CROSSING_REACH - nearest) * GRADIENT


## Kreuzungen, die von einem Stützpunkt aus auf der Straße bald folgen, mit ihrer Entfernung. Ein
## Fußweg, der von der Straße abzweigt und unter ihr hindurchführt, gehört nicht dazu.
func _crossings_from(start: int) -> Dictionary[int, float]:
	var is_road: bool = _profile.links_at(start).any(_is_drivable)
	var result: Dictionary[int, float] = {}
	var distances: Dictionary[int, float] = {start: 0.0}
	var open: PackedInt32Array = [start]
	var next: int = 0
	while next < open.size():
		var sample: int = open[next]
		next += 1
		for number: int in _crossings_at.get(sample, PackedInt32Array()) as PackedInt32Array:
			if not result.has(number):
				result[number] = distances[sample]
		for link: RoadProfile.Link in _profile.links_at(sample):
			if is_road and not _is_drivable(link):
				continue
			var other: int = link.other(sample)
			var distance: float = distances[sample] + link.length
			if distance < _CROSSING_REACH and not distances.has(other):
				distances[other] = distance
				open.append(other)
	return result


static func _is_drivable(link: RoadProfile.Link) -> bool:
	return WorldTypes.is_drivable(link.road_class)
