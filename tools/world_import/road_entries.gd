class_name RoadEntries
extends RefCounted
## Einmündungen im Höhenverlauf: Die durchgehende Straße gibt die Höhe vor; einmündende laufen neben
## ihr eben an und steigen erst danach.


## Einmündung einer Straße in eine durchgehende.
class Entry:
	extends RefCounted
	var node: int
	var link: RoadProfile.Link
	## Rang der durchgehenden Straße.
	var rank: float
	## So weit seitlich liegen beide Straßen noch übereinander.
	var least: float
	## Bis zu diesem seitlichen Abstand gehört die Fläche zur Kreuzung.
	var zone: float
	## So weit reicht die ebene Fläche höchstens in die einmündende Straße.
	var longest: float
	## Auf dieser Länge dahinter wächst die Steigung bis zur größten.
	var ramp: float
	## Stellen der einmündenden Straße, von der Kreuzung aus nach außen.
	var trail: Array[Place] = []


## Durchgehende Straße rund um eine Kreuzung.
class Course:
	extends RefCounted
	var samples: PackedInt32Array = []
	## Strecke von der Kreuzung aus, nach beiden Seiten positiv.
	var distances: PackedFloat32Array = []


## Stützpunkt der einmündenden Straße.
class Place:
	extends RefCounted
	var sample: int
	var link: RoadProfile.Link
	## Nummer der Stelle davor, -1 hinter der Kreuzung.
	var previous: int = -1
	## Ob bis hierher alles zur ebenen Fläche gehört.
	var is_flat_before: bool = true
	var travelled: float = 0.0
	## Strecke seit dem Ende der ebenen Fläche.
	var beyond: float = 0.0
	var gradient: float = 0.0
	## Stützpunkte der durchgehenden Straße um den Fußpunkt und dessen Lage dazwischen.
	var from: int
	var to: int
	var share: float
	## Größter Höhenunterschied zum Fußpunkt.
	var room: float
	## Ob die Straße hier schon so steil sein darf wie sonst.
	var is_free: bool


## Gefälle quer zur durchgehenden Straße innerhalb der Kreuzung.
const _CROSS_FALL: float = 0.012
## Je schneller die Straße, desto sachter beginnt ihre Steigung.
const _RAMPS: Dictionary[WorldTypes.RoadClass, float] = {
	WorldTypes.RoadClass.MOTORWAY: 40.0,
	WorldTypes.RoadClass.LINK: 30.0,
	WorldTypes.RoadClass.MAIN: 30.0,
	WorldTypes.RoadClass.MINOR: 24.0,
}
const _SHORTEST_RAMP: float = 8.0
## Weiter als so weit hinter der Rampe schränkt eine Einmündung die Höhe nicht mehr ein.
const _FARTHEST: float = 60.0

var _profile: RoadProfile
var _entries: Array[Entry] = []
## Rang der durchgehenden Straße je Kreuzung.
var _ranks: Dictionary[int, float] = {}


func _init(profile: RoadProfile) -> void:
	_profile = profile


## Das wichtigste und zugleich gestreckteste Paar an einer Kreuzung.
func find_through(sample: int, links: Array[RoadProfile.Link]) -> Array[RoadProfile.Link]:
	const BEND_COST: float = 1.5
	var result: Array[RoadProfile.Link] = []
	if links.size() < 3:
		return result
	var best: float = INF
	for first: int in links.size():
		for second: int in range(first + 1, links.size()):
			var a: Vector2 = _profile.positions[sample] - _profile.positions[links[first].other(sample)]
			var b: Vector2 = _profile.positions[links[second].other(sample)] - _profile.positions[sample]
			var cost: float = (
				links[first].rank + links[second].rank + absf(a.angle_to(b)) * BEND_COST
			)
			if cost < best:
				best = cost
				result = [links[first], links[second]]
	return result


func add(sample: int, through: Array[RoadProfile.Link], link: RoadProfile.Link) -> void:
	const CORNERS: Dictionary[WorldTypes.RoadClass, float] = {
		WorldTypes.RoadClass.SERVICE: 3.5, WorldTypes.RoadClass.LOCAL: 6.0,
		WorldTypes.RoadClass.LIVING: 6.0, WorldTypes.RoadClass.TRACK: 1.5,
		WorldTypes.RoadClass.PATH: 1.0, WorldTypes.RoadClass.STEPS: 1.0,
	}
	var entry: Entry = Entry.new()
	entry.node = sample
	entry.link = link
	entry.rank = maxf(through[0].rank, through[1].rank)
	var half: float = maxf(through[0].half_width, through[1].half_width)
	entry.least = half + link.half_width
	entry.zone = half + CORNERS.get(link.road_class, 9.0)
	_entries.append(entry)
	_ranks[sample] = entry.rank
	if link.from == sample:
		link.joins_from = true
	else:
		link.joins_to = true


## Verfolgt alle einmündenden Straßen; davor müssen alle Kreuzungen bekannt sein.
func trace() -> void:
	# Weniger wichtige Kreuzungen folgen den wichtigeren dicht daneben.
	_entries.sort_custom(func(a: Entry, b: Entry) -> bool: return a.rank < b.rank)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(
		func(number: int) -> void: _trace(_entries[number]), _entries.size()
	))


## Stützpunkte in den ebenen Flächen folgen nur noch der durchgehenden Straße.
func hold() -> void:
	for entry: Entry in _entries:
		for place: Place in entry.trail:
			if place.beyond == 0.0:
				_profile.held[place.sample] = 1


## Gleicht alle Einmündungen an die durchgehenden Straßen an.
func level() -> void:
	var heights: PackedFloat32Array = _profile.heights
	for entry: Entry in _entries:
		var is_done: PackedByteArray = []
		is_done.resize(entry.trail.size())
		for number: int in entry.trail.size():
			var place: Place = entry.trail[number]
			if place.is_free and is_done[place.previous] == 1:
				is_done[number] = 1
				continue
			var beside: float = lerpf(heights[place.from], heights[place.to], place.share)
			var height: float = heights[place.sample]
			heights[place.sample] = clampf(height, beside - place.room, beside + place.room)
			if place.is_free and is_equal_approx(height, heights[place.sample]):
				is_done[number] = 1


## Endet die einmündende Straße bald an der nächsten Kreuzung, bleibt dazwischen Platz für den
## Höhenunterschied, falls jene nicht einfach mitzieht.
func _measure(entry: Entry) -> void:
	const LONGEST: float = 32.0
	const ZONE_SHARE: float = 0.2
	const RAMP_SHARE: float = 0.25
	var link: RoadProfile.Link = entry.link
	var here: int = link.other(entry.node)
	var length: float = link.length
	while _profile.links[here].size() == 2 and length * ZONE_SHARE < LONGEST:
		link = _profile.links[here][1] if _profile.links[here][0] == link else _profile.links[here][0]
		here = link.other(here)
		length += link.length
	var rank: float = _ranks.get(here, INF)
	var is_followed: bool = rank > entry.rank and link.rank <= rank
	entry.longest = LONGEST if is_followed else minf(length * ZONE_SHARE, LONGEST)
	entry.ramp = maxf(
		minf(_RAMPS.get(entry.link.road_class, 0.0) as float, length * RAMP_SHARE), _SHORTEST_RAMP
	)


## Folgt einer einmündenden Straße und allen, die gleich dahinter von ihr abzweigen.
func _trace(entry: Entry) -> void:
	var course: Course = _course_through(entry.node)
	_measure(entry)
	var seen: Dictionary[int, bool] = {}
	for sample: int in course.samples:
		seen[sample] = true
	var open: Array[Place] = [_next_place(entry.node, entry.link, null, -1)]
	while not open.is_empty():
		var place: Place = open.pop_back()
		# Kreuzungen auf dem Weg ziehen mit, aber nicht für eine Verbindung, die unwichtiger ist.
		var rank: float = _ranks.get(place.sample, INF)
		if seen.has(place.sample) or _profile.is_lifted(place.sample) or place.link.rank > rank:
			continue
		seen[place.sample] = true
		_find_foot(place, course)
		_give_room(entry, place)
		entry.trail.append(place)
		if place.beyond > entry.ramp + _FARTHEST:
			continue
		for link: RoadProfile.Link in _profile.links_at(place.sample):
			if link != place.link:
				open.append(_next_place(place.sample, link, place, entry.trail.size() - 1))


static func _next_place(from: int, link: RoadProfile.Link, before: Place, number: int) -> Place:
	var place: Place = Place.new()
	place.sample = link.other(from)
	place.link = link
	place.previous = number
	if before != null:
		place.is_flat_before = before.beyond == 0.0
		place.travelled = before.travelled
		place.beyond = before.beyond
		place.gradient = before.gradient
	place.travelled += link.length
	place.beyond += link.length
	place.gradient = maxf(place.gradient, RoadProfile.gradient_of(link.road_class))
	return place


## Die durchgehende Straße von einem Stück vor der Kreuzung bis ein Stück dahinter.
func _course_through(node: int) -> Course:
	const REACH: float = 70.0
	var course: Course = Course.new()
	for start: int in _profile.through[node]:
		var before: int = node
		var here: int = start
		var travelled: float = 0.0
		while travelled < REACH and here != node:
			travelled += _profile.positions[before].distance_to(_profile.positions[here])
			course.samples.append(here)
			course.distances.append(travelled)
			var next: int = _next_through(here, before)
			if next < 0:
				break
			before = here
			here = next
		if start == _profile.through[node][0]:
			course.samples.reverse()
			course.distances.reverse()
			course.samples.append(node)
			course.distances.append(0.0)
	return course


## Nächster Stützpunkt, wenn man auf der durchgehenden Straße bleibt; -1, wo sie endet.
func _next_through(here: int, before: int) -> int:
	if _profile.through.has(here):
		var pair: PackedInt32Array = _profile.through[here]
		return -1 if before not in pair else pair[1 if pair[0] == before else 0]
	for link: RoadProfile.Link in _profile.links_at(here):
		if link.other(here) != before:
			return link.other(here)
	return -1


## Sucht die Stelle der durchgehenden Straße, die am nächsten liegt. Sie darf von der Kreuzung aus
## kaum weiter entfernt sein: In engen Schleifen kommen sich sonst ganz verschiedene Stellen nahe.
func _find_foot(place: Place, course: Course) -> void:
	const AHEAD: float = 4.0
	var here: Vector2 = _profile.positions[place.sample]
	var nearest: float = INF
	for index: int in range(1, course.samples.size()):
		if minf(course.distances[index - 1], course.distances[index]) > place.travelled + AHEAD:
			continue
		var a: Vector2 = _profile.positions[course.samples[index - 1]]
		var b: Vector2 = _profile.positions[course.samples[index]]
		var foot: Vector2 = Geometry2D.get_closest_point_to_segment(here, a, b)
		var distance: float = foot.distance_squared_to(here)
		if distance < nearest:
			nearest = distance
			place.from = course.samples[index - 1]
			place.to = course.samples[index]
			place.share = a.distance_to(foot) / maxf(a.distance_to(b), 0.001)


## Neben der durchgehenden Straße bleibt es eben; dahinter wächst der Höhenunterschied erst sacht,
## dann mit der größten Steigung.
func _give_room(entry: Entry, place: Place) -> void:
	const LONGEST_OVERLAP: float = 60.0
	var foot: Vector2 = _profile.positions[place.from].lerp(_profile.positions[place.to], place.share)
	var beside: float = foot.distance_to(_profile.positions[place.sample])
	if beside < entry.least and place.travelled < LONGEST_OVERLAP and place.is_flat_before:
		place.beyond = 0.0
	else:
		place.beyond = clampf(
			maxf(beside - entry.zone, place.travelled - entry.longest), 0.0, place.beyond
		)
	place.room = _CROSS_FALL * minf(beside, entry.zone)
	if place.beyond < entry.ramp:
		place.room += place.gradient * place.beyond * place.beyond / (2.0 * entry.ramp)
	else:
		place.room += place.gradient * (place.beyond - entry.ramp * 0.5)
	place.is_free = place.beyond > entry.ramp
