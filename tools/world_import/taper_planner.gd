class_name TaperPlanner
extends RefCounted
## Glättet Breitenwechsel: Eine Straße weitet sich allmählich auf, bevor sie in einen breiteren
## Abschnitt übergeht, etwa vor einem Abbiegestreifen.
##
## Auf Autobahnen wächst die Fahrbahn dabei nur nach rechts. Auffahrten reichen in OpenStreetMap
## bis zur Achse der Autobahn; hier schließen sie an deren äußeren Fahrstreifen an.


## Ende eines Abschnitts an einem Knoten.
class End:
	extends RefCounted
	var segment: RoadSegment
	var at_end: bool

	func _init(p_segment: RoadSegment, p_at_end: bool) -> void:
		segment = p_segment
		at_end = p_at_end

	## Vom Knoten weg.
	func outward() -> Vector2:
		var line: PackedVector3Array = segment.points
		return TaperPlanner._flat(line[-2] - line[-1] if at_end else line[1] - line[0]).normalized()

	func width() -> float:
		return segment.width_at_end(at_end)

	func opposite() -> End:
		return End.new(segment, not at_end)

	func widen(to: float, taper: float) -> void:
		if at_end:
			segment.end_width = to
			segment.end_taper = taper
		else:
			segment.start_width = to
			segment.start_taper = taper


## Kennzeichen für Straßen, die Häuser einengen; sie werden nirgends breiter.
const SQUEEZED: StringName = &"squeezed"
const _LEAST_GAP: float = 0.05
const _SHORTEST: float = 6.0
const _LONGEST: float = 60.0
## Kürzere Stücke zwischen zwei Kreuzungen bleiben ganz breit und geben die Aufweitung an den
## nächsten Abschnitt weiter.
const _LEAST_ROOM: float = 18.0
const _LEAST_LOCAL_ROOM: float = 4.0
## Kürzere Einbahnstücke außerhalb von Wohnstraßen führen an einer Verkehrsinsel vorbei.
const _LONGEST_ISLAND: float = 80.0
const _ISLAND_LANE: float = 4.5
const _ISLAND_LANE_FOR_BUSES: float = 5.5

var _ends: Dictionary[int, Array] = {}


## Setzt voraus, dass die Kreuzungen schon einmal berechnet sind: Von ihnen hängt ab, wie viel
## von jedem Abschnitt sichtbar bleibt.
static func plan(segments: Array[RoadSegment]) -> void:
	var planner: TaperPlanner = TaperPlanner.new()
	for segment: RoadSegment in segments:
		if segment.is_drivable():
			_widen_island(segment)
			planner._register(segment.start_node, End.new(segment, false))
			planner._register(segment.end_node, End.new(segment, true))
	for node: int in planner._ends:
		planner._match_widths(node)
	planner._align_motorways(segments)


## Passt die Aufweitungen an das sichtbare Stück zwischen den Kreuzungen an.
static func settle(segments: Array[RoadSegment]) -> void:
	for segment: RoadSegment in segments:
		var wanted: float = segment.start_taper + segment.end_taper
		var room: float = _room_of(segment)
		if wanted <= room:
			continue
		if is_equal_approx(segment.start_width, segment.end_width):
			# Beide Übergänge zusammen ergeben überall die volle Breite.
			segment.start_taper = room
			segment.end_taper = room
		else:
			segment.start_taper *= room / wanted
			segment.end_taper *= room / wanted


static func _room_of(segment: RoadSegment) -> float:
	return segment.length() - segment.start_trim - segment.end_trim


func _register(node: int, end: End) -> void:
	if not _ends.has(node):
		_ends[node] = []
	_ends[node].append(end)


## Neben Verkehrsinseln brauchen lange Fahrzeuge breitere Fahrstreifen. Sie wachsen nach außen,
## damit die Insel bleibt.
static func _widen_island(segment: RoadSegment) -> void:
	const RAMP: float = 8.0
	var is_bus_lane: bool = segment.has_meta(&"bus")
	var is_through_road: bool = segment.road_class in [WorldTypes.RoadClass.MAIN, WorldTypes.RoadClass.MINOR]
	if not segment.oneway or segment.has_meta(SQUEEZED) or segment.length() > _LONGEST_ISLAND:
		return
	if not is_through_road and not (is_bus_lane and segment.road_class == WorldTypes.RoadClass.LOCAL):
		return
	var wider: float = maxf(segment.width, _ISLAND_LANE_FOR_BUSES if is_bus_lane else _ISLAND_LANE)
	var shift: float = (wider - segment.width) * 0.5
	segment.width = wider
	var amounts: PackedFloat32Array = []
	var total: float = segment.length()
	var travelled: float = 0.0
	for index: int in segment.points.size():
		if index > 0:
			travelled += segment.points[index - 1].distance_to(segment.points[index])
		amounts.append(shift * smoothstep(0.0, RAMP, minf(travelled, total - travelled)))
	_move_right(segment, amounts)


## Die beiden Abschnitte, zwischen denen eine Straße an einem Knoten durchläuft; leer, wo sie
## abknickt oder sich gleichrangige kreuzen.
func _through_pair(node: int) -> Array[End]:
	const SHARPEST: float = deg_to_rad(30.0)
	var none: Array[End] = []
	var ends: Array[End] = []
	ends.assign(_ends[node])
	var motorways: Array[End] = ends.filter(func(end: End) -> bool:
		return end.segment.road_class == WorldTypes.RoadClass.MOTORWAY
	)
	if motorways.size() == 2:
		return motorways
	if ends.size() != 2:
		var best: float = INF
		for end: End in ends:
			if RoadLanes.has_centre_line(end.segment):
				best = minf(best, end.segment.rank())
		ends = ends.filter(func(end: End) -> bool:
			return RoadLanes.has_centre_line(end.segment) and end.segment.rank() == best
		)
	if ends.size() != 2 or ends[0].segment == ends[1].segment:
		return none
	if RoadLanes.has_centre_line(ends[0].segment):
		return ends
	return ends if absf(ends[0].outward().angle_to(-ends[1].outward())) < SHARPEST else none


func _match_widths(node: int) -> void:
	var pair: Array[End] = _through_pair(node)
	if pair.size() < 2 or absf(pair[0].width() - pair[1].width()) < _LEAST_GAP:
		return
	var narrow: End = pair[0] if pair[0].width() < pair[1].width() else pair[1]
	var wide: End = pair[1] if narrow == pair[0] else pair[0]
	if narrow.segment.has_meta(SQUEEZED):
		wide.widen(narrow.width(), _taper_length(wide.width() - narrow.width(), wide.segment))
	else:
		_widen(narrow, wide.width())


## Weitet das Ende eines Abschnitts auf. Ist er zu kurz, bleibt er bis zum anderen Ende breit, und
## der nächste übernimmt.
func _widen(end: End, width: float) -> void:
	var taper: float = _taper_length(width - end.width(), end.segment)
	end.widen(width, taper)
	var is_local: bool = end.segment.road_class >= WorldTypes.RoadClass.LOCAL
	var far: End = end.opposite()
	if (
		_room_of(end.segment) > (_LEAST_LOCAL_ROOM if is_local else _LEAST_ROOM)
		or far.width() > width - _LEAST_GAP
	):
		return
	far.widen(width, taper)
	for next: End in _through_pair(end.segment.end_node if far.at_end else end.segment.start_node):
		if next.segment != end.segment and next.width() < width - _LEAST_GAP and not next.segment.has_meta(SQUEEZED):
			_widen(next, width)


## Nach den Richtlinien für Landstraßen: Tempo mal Wurzel aus einem Drittel des Versatzes je Seite.
static func _taper_length(gap: float, segment: RoadSegment) -> float:
	var length: float = segment.speed_limit * sqrt(gap / 6.0)
	if segment.road_class >= WorldTypes.RoadClass.LOCAL:
		length *= 0.3
	return clampf(length, _SHORTEST, _LONGEST)


func _align_motorways(segments: Array[RoadSegment]) -> void:
	for node: int in _ends:
		var pair: Array[End] = _through_pair(node)
		if pair.size() < 2 or pair[0].segment.road_class != WorldTypes.RoadClass.MOTORWAY:
			continue
		# Der eine Abschnitt endet hier, der andere beginnt.
		var into: End = pair[0] if pair[0].at_end else pair[1]
		var out: End = pair[1] if pair[0].at_end else pair[0]
		var along: Vector2 = (out.outward() - into.outward()).normalized()
		into.segment.end_tangent = along
		out.segment.start_tangent = along
		var axis: PackedVector2Array = []
		for point: Vector3 in into.segment.points + out.segment.points:
			axis.append(_flat(point))
		for end: End in _ends[node]:
			if end.segment.road_class == WorldTypes.RoadClass.LINK and end.segment.oneway:
				_attach_ramp(end, axis, out.segment)
	for segment: RoadSegment in segments:
		if segment.road_class == WorldTypes.RoadClass.MOTORWAY:
			var amounts: PackedFloat32Array = segment.halves()
			for index: int in amounts.size():
				amounts[index] -= _left_of(segment)
			_move_right(segment, amounts)


## So weit links der Achse beginnt die Fahrbahn einer Autobahn: In OpenStreetMap verläuft die Achse
## zwischen den beiden durchgehenden Fahrstreifen.
static func _left_of(segment: RoadSegment) -> float:
	var section: Vector3 = RoadLanes.section_of(segment)
	return section.x + section.y


## Rückt das Ende einer Auffahrt so weit nach rechts, dass sie in der Mitte des äußeren
## Fahrstreifens ankommt.
static func _attach_ramp(end: End, axis: PackedVector2Array, road: RoadSegment) -> void:
	const PASSES: int = 6
	var section: Vector3 = RoadLanes.section_of(road)
	var outer: float = road.width_at_end(false) - _left_of(road) - section.z - section.y * 0.5
	var count: int = end.segment.points.size()
	var amounts: PackedFloat32Array = []
	amounts.resize(count)
	for step: int in count:
		var index: int = count - 1 - step if end.at_end else step
		var missing: float = outer - _offset_from(axis, _flat(end.segment.points[index]))
		if missing <= 0.0:
			break
		amounts[index] = missing
	for _pass: int in PASSES:
		var before: PackedFloat32Array = amounts.duplicate()
		for index: int in range(1, count - 1):
			amounts[index] = (before[index - 1] + before[index] * 2.0 + before[index + 1]) * 0.25
	_move_right(end.segment, amounts)


## Seitlicher Abstand von einer Linie, rechts positiv.
static func _offset_from(line: PackedVector2Array, place: Vector2) -> float:
	var nearest: float = INF
	var result: float = 0.0
	for index: int in range(1, line.size()):
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(place, line[index - 1], line[index])
		var distance: float = closest.distance_to(place)
		if distance < nearest:
			nearest = distance
			var is_right: bool = (line[index] - line[index - 1]).cross(place - line[index - 1]) >= 0.0
			result = distance if is_right else -distance
	return result


## Verschiebt jeden Punkt der Mittellinie um seinen Betrag nach rechts.
static func _move_right(segment: RoadSegment, amounts: PackedFloat32Array) -> void:
	var moved: PackedVector3Array = segment.points.duplicate()
	var last: int = moved.size() - 1
	for index: int in moved.size():
		var ahead: Vector2 = _flat(segment.points[mini(index + 1, last)] - segment.points[maxi(index - 1, 0)])
		if index == 0 and segment.start_tangent != Vector2.ZERO:
			ahead = segment.start_tangent
		elif index == last and segment.end_tangent != Vector2.ZERO:
			ahead = segment.end_tangent
		ahead = ahead.normalized()
		moved[index] += Vector3(-ahead.y, 0.0, ahead.x) * amounts[index]
	segment.points = moved


static func _flat(place: Vector3) -> Vector2:
	return Vector2(place.x, place.z)
