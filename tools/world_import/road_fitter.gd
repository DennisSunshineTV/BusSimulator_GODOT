class_name RoadFitter
extends RefCounted
## Passt Straßen in die Bebauung ein: Lage zwischen den Häusern, Tempolimit, Fahrbahnbreite und
## Gehwege.

const _TOWN_BUILDING_DISTANCE: float = 24.0
## Abstand der Fahrbahn von Hauswänden.
const _WALL_GAP: float = 0.2
## So schmal werden enge Gassen höchstens; wo ein Linienbus fährt, muss er hindurchpassen.
const _NARROWEST_ALLEY: float = 2.2
const _NARROWEST_BUS_ROAD: float = 2.8

var _houses: BuildingCollector
var _ground: GroundBuilder


func _init(houses: BuildingCollector, ground: GroundBuilder) -> void:
	_houses = houses
	_ground = ground


## Gehwege nur so breit, wie es die Bebauung zulässt; enge Gassen werden schmaler.
func fit(segments: Array[RoadSegment]) -> void:
	var centerer: RoadCenterer = RoadCenterer.new(_houses.walls)
	for segment: RoadSegment in segments:
		if not segment.is_drivable():
			continue
		_detect_town(segment)
		if segment.road_class > WorldTypes.RoadClass.LINK and not segment.bridge:
			centerer.center(segment, segment.width * 0.5 + _WALL_GAP)
		var free: Vector2 = _free_width(segment, 1, segment.points.size() - 1)
		var narrowest: float = minf(free.x, free.y)
		var usual: float = segment.width
		if narrowest < segment.width * 0.5 + _WALL_GAP and not segment.bridge:
			var least: float = _NARROWEST_BUS_ROAD if segment.has_meta(&"bus") else _NARROWEST_ALLEY
			segment.width = maxf(least, minf(segment.width, (narrowest - _WALL_GAP) * 2.0))
			segment.set_meta(TaperPlanner.SQUEEZED, true)
		var wanted: Vector2 = _wanted_sidewalks(segment)
		var half: float = segment.width * 0.5 + 0.05
		segment.sidewalk_left = _usable(minf(wanted.x, free.x - half))
		segment.sidewalk_right = _usable(minf(wanted.y, free.y - half))
		if segment.width < usual and segment.has_meta(&"bus"):
			_use_gaps(segment, usual)


func _detect_town(segment: RoadSegment) -> void:
	var inside: int = 0
	for point: Vector3 in segment.points:
		var place: Vector2 = Vector2(point.x, point.z)
		if _ground.is_built_up(place) or not _houses.is_free(place, _TOWN_BUILDING_DISTANCE):
			inside += 1
	segment.in_town = (
		segment.road_class > WorldTypes.RoadClass.LINK and inside * 2 > segment.points.size()
	)
	if segment.speed_limit == 0:
		match segment.road_class:
			WorldTypes.RoadClass.MOTORWAY:
				segment.speed_limit = 130
			WorldTypes.RoadClass.LIVING:
				segment.speed_limit = 7
			_:
				segment.speed_limit = 50 if segment.in_town else 100


## Wo die Häuser weiter auseinanderstehen als an der engsten Stelle, braucht ein Linienbus den Platz.
## An den Enden bleibt die Breite gleich, damit die Kreuzungen anschließen.
func _use_gaps(segment: RoadSegment, usual: float) -> void:
	const SPACING: float = 3.0
	const END: float = 14.0
	const REACH: float = 4.0
	## Zunahme der Breite je Meter.
	const GROWTH: float = 0.12
	const LEAST: float = 0.3
	var length: float = segment.length()
	var count: int = maxi(2, ceili(length / SPACING) + 1)
	var step: float = length / (count - 1)
	var room: PackedFloat32Array = []
	room.resize(count)
	room.fill(usual - segment.width)
	var travelled: float = 0.0
	for index: int in range(1, segment.points.size()):
		var free: Vector2 = _free_width(segment, index, index)
		var part: float = segment.points[index - 1].distance_to(segment.points[index])
		var half: float = minf(free.x - segment.sidewalk_left, free.y - segment.sidewalk_right) - _WALL_GAP
		for number: int in count:
			if number * step > travelled - REACH and number * step < travelled + part + REACH:
				room[number] = minf(room[number], maxf(half * 2.0 - segment.width, 0.0))
		travelled += part
	var ends: Vector2 = Vector2(INF, INF)
	for number: int in count:
		if number * step <= END:
			ends.x = minf(ends.x, room[number])
		if length - number * step <= END:
			ends.y = minf(ends.y, room[number])
	for number: int in count:
		if number * step <= END:
			room[number] = ends.x
		if length - number * step <= END:
			room[number] = minf(ends.y, room[number])
	for number: int in range(1, count):
		room[number] = minf(room[number], room[number - 1] + GROWTH * step)
	for number: int in range(count - 2, -1, -1):
		room[number] = minf(room[number], room[number + 1] + GROWTH * step)
	if (Array(room).max() as float) > LEAST:
		segment.extra_width = room


## Freier Abstand von der Mittellinie zur nächsten Hauswand links (x) und rechts (y), zwischen den
## Punkten vor [param first] und [param last].
func _free_width(segment: RoadSegment, first: int, last: int) -> Vector2:
	const REACH: float = 12.0
	var free: Vector2 = Vector2(REACH, REACH)
	for index: int in range(first, last + 1):
		var a: Vector2 = Vector2(segment.points[index - 1].x, segment.points[index - 1].z)
		var b: Vector2 = Vector2(segment.points[index].x, segment.points[index].z)
		var direction: Vector2 = (b - a).normalized()
		for edge: int in _houses.walls.near((a + b) * 0.5, REACH):
			var pair: PackedVector2Array = Geometry2D.get_closest_points_between_segments(
				a, b, _houses.walls.starts[edge], _houses.walls.ends[edge]
			)
			var offset: Vector2 = pair[1] - pair[0]
			var side: float = offset.dot(Vector2(-direction.y, direction.x))
			# Häuser vor Kopf (Straßenende) begrenzen die Breite nicht.
			if absf(side) < offset.length() * 0.7:
				continue
			if side < 0.0:
				free.x = minf(free.x, offset.length())
			else:
				free.y = minf(free.y, offset.length())
	return free


static func _wanted_sidewalks(segment: RoadSegment) -> Vector2:
	const WIDTH: float = 1.6
	match segment.get_meta(&"sidewalk", "") as String:
		"both", "yes": return Vector2(WIDTH, WIDTH)
		"left": return Vector2(WIDTH, 0.0)
		"right": return Vector2(0.0, WIDTH)
		"no", "none", "separate": return Vector2.ZERO
	var typical: bool = segment.road_class in [
		WorldTypes.RoadClass.MAIN, WorldTypes.RoadClass.MINOR, WorldTypes.RoadClass.LOCAL
	]
	return Vector2(WIDTH, WIDTH) if segment.in_town and typical else Vector2.ZERO


static func _usable(width: float) -> float:
	return width if width >= 0.6 else 0.0
