class_name FixturePlanner
extends RefCounted
## Stellt einzelne Gegenstände aus der Karte auf und richtet Spielplätze ein.

## Eigenschaften in OSM, die genau einem Gegenstand entsprechen.
const _SINGLES: Dictionary[String, Fixture.Kind] = {
	"amenity=waste_basket": Fixture.Kind.BASKET, "amenity=post_box": Fixture.Kind.POST_BOX,
	"amenity=recycling": Fixture.Kind.GLASS_BANK, "information=board": Fixture.Kind.INFO_BOARD,
	"information=map": Fixture.Kind.INFO_BOARD, "information=guidepost": Fixture.Kind.GUIDE_POST,
	"leisure=picnic_table": Fixture.Kind.PICNIC_TABLE, "historic=wayside_cross": Fixture.Kind.CROSS,
	"historic=wayside_shrine": Fixture.Kind.SHRINE, "historic=memorial": Fixture.Kind.MEMORIAL,
	"amenity=hunting_stand": Fixture.Kind.HIDE, "amenity=vending_machine": Fixture.Kind.VENDING,
	"amenity=fountain": Fixture.Kind.FOUNTAIN, "amenity=charging_station": Fixture.Kind.CHARGER,
	"emergency=phone": Fixture.Kind.PHONE, "man_made=fuel_pump": Fixture.Kind.PUMP,
	"playground=swing": Fixture.Kind.SWING, "playground=sandpit": Fixture.Kind.SANDPIT,
	"playground=slide": Fixture.Kind.SLIDE, "man_made=storage_tank": Fixture.Kind.SILO,
}
## Spielgeräte in der Reihenfolge, in der sie aufgestellt werden, und ihr Platzbedarf.
const _TOYS: Array[Fixture.Kind] = [
	Fixture.Kind.SLIDE, Fixture.Kind.SWING, Fixture.Kind.SANDPIT, Fixture.Kind.SPRINGER,
	Fixture.Kind.SEESAW, Fixture.Kind.CLIMBER, Fixture.Kind.SPRINGER,
]
const _TOY_ROOM: Array[float] = [3.0, 3.0, 2.5, 1.2, 2.0, 3.2, 1.2]
const _NODE_PLAYGROUND: float = 10.0
const _MOTORWAY_GAP: float = 2.5

## Ort (x, y) und Drehung (z), dazu je einer aus [enum Fixture.Kind].
var places: PackedVector3Array = []
var kinds: PackedByteArray = []

var _points: PointBuilder
var _yards: YardPlanner
var _ground: GroundBuilder
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(points: PointBuilder, yards: YardPlanner, ground: GroundBuilder) -> void:
	_points = points
	_yards = yards
	_ground = ground


func add(kind: Fixture.Kind, place: Vector2, front: Vector2) -> void:
	places.append(Vector3(place.x, place.y, front.angle()))
	kinds.append(kind)


func plan(extract: OsmExtract, areas: Array[OsmExtract.Area], bounds: Rect2) -> void:
	for id: int in extract.node_tags:
		var place: Vector2 = extract.positions[id]
		if bounds.has_point(place):
			_plan_single(extract.node_tags[id], place, id)
	for area: OsmExtract.Area in areas:
		var middle: Vector2 = RoadCorridors.bounds_of(area.outer).get_center()
		if not bounds.has_point(middle):
			continue
		if area.tag("leisure") == "playground":
			_furnish_playground(area.outer, area.id)
		elif area.tag("building").is_empty():
			_plan_single(area.tags, middle, area.id)
	_add_bench_baskets()


func _plan_single(tags: Dictionary, place: Vector2, id: int) -> void:
	if tags.get("leisure", "") == "playground":
		var outline: PackedVector2Array = []
		for corner: int in 10:
			outline.append(place + Vector2.from_angle(TAU * corner / 10.0) * _NODE_PLAYGROUND)
		_furnish_playground(outline, id)
		return
	for key: String in tags:
		var name: String = "%s=%s" % [key, tags[key]]
		if _SINGLES.has(name):
			_add_single(_SINGLES[name], tags, place)
			return


func _add_single(kind: Fixture.Kind, tags: Dictionary, place: Vector2) -> void:
	if tags.get("memorial", "") in ["stolperstein", "plaque"] or tags.get("location", "") == "underground":
		return
	# Doppelseitige Zapfsäulen sind in der Karte zwei Punkte.
	for number: int in places.size():
		if kinds[number] == kind and Vector2(places[number].x, places[number].y).distance_to(place) < 1.6:
			return
	# Zapfsäulen stehen unter dem Dach der Tankstelle.
	var gap: float = _gap_of(kind)
	var free: Vector2 = (
		_points.roadside.off_roads(place) if kind == Fixture.Kind.PUMP
		else _points.beside_roads(place, maxf(RoadsideIndex.CORNER_GAP, gap), gap)
	)
	if free == Vector2.INF:
		return
	# Neben der Autobahn stehen nur Notrufsäulen; Wegweiser und Bänke gehören zu Wegen darunter.
	if kind != Fixture.Kind.PHONE and _points.roadside.is_on_road(free, _MOTORWAY_GAP, WorldTypes.RoadClass.LINK):
		return
	var front: Vector2 = _points.roadside.toward_road(free)
	var direction: String = tags.get("direction", "")
	if direction.is_valid_float():
		front = Vector2.UP.rotated(deg_to_rad(direction.to_float()))
	elif kind == Fixture.Kind.HIDE:
		front = _open_direction(free)
	add(kind, free, front)


## Abstand der Mitte vom Fahrbahnrand. Wegweiser strecken ihre Arme zur Straße hin aus.
static func _gap_of(kind: Fixture.Kind) -> float:
	const ARMS: float = 1.0
	const SPARE: float = 0.3
	const MOST: float = 1.5
	if kind == Fixture.Kind.GUIDE_POST:
		return ARMS
	var half: Vector3 = Fixture.OBSTACLES.get(kind, Vector3.ZERO)
	return clampf(maxf(half.x, half.z) + SPARE, RoadsideIndex.ROADSIDE_GAP, MOST)


## Richtung mit der freiesten Sicht über Felder und Wiesen.
func _open_direction(place: Vector2) -> Vector2:
	var best: float = -1.0
	var result: Vector2 = Vector2.DOWN
	for turn: int in 8:
		var toward: Vector2 = Vector2.from_angle(turn * TAU / 8.0)
		var view: float = 0.0
		for step: int in 6:
			var kind: WorldTypes.Ground = _ground.ground_type_at(place + toward * (step + 1) * 14.0)
			if kind != WorldTypes.Ground.FOREST:
				view += 1.0 / (step + 1.0)
		if view > best:
			best = view
			result = toward
	return result


## Ob weder Straßen und Wege noch Gebäude in die Umgebung ragen.
func is_clear(place: Vector2, distance: float) -> bool:
	const PROBES: int = 8
	if _yards.roads.has(place) or _yards.houses.has(place):
		return false
	for probe: int in PROBES:
		var at: Vector2 = place + Vector2.from_angle(probe * TAU / PROBES) * distance
		if _yards.roads.has(at) or _yards.houses.has(at):
			return false
	return true


## Verteilt Geräte, Bänke und einen Papierkorb auf einem Spielplatz.
func _furnish_playground(outline: PackedVector2Array, id: int) -> void:
	const TRIES: int = 60
	const AREA_PER_TOY: float = 55.0
	_random.seed = id
	var box: Rect2 = RoadCorridors.bounds_of(outline)
	var count: int = clampi(floori(Polygons.area(outline) / AREA_PER_TOY), 2, _TOYS.size())
	var taken: PackedVector3Array = []
	for toy: int in count:
		var room: float = _TOY_ROOM[toy]
		for attempt: int in TRIES:
			var place: Vector2 = box.position + Vector2(_random.randf(), _random.randf()) * box.size
			if _fits(place, room, outline, taken) and is_clear(place, room):
				taken.append(Vector3(place.x, place.y, room))
				add(_TOYS[toy], place, Vector2.from_angle(_random.randf() * TAU))
				break
	if taken.is_empty():
		return
	for share: float in [0.15, 0.6] as Array[float]:
		var corner: int = floori(outline.size() * share)
		var middle: Vector2 = box.get_center()
		var place: Vector2 = outline[corner].lerp(outline[(corner + 1) % outline.size()], 0.5)
		place += place.direction_to(middle) * 1.2
		if _fits(place, 0.4, outline, taken) and is_clear(place, 1.0):
			_points.add_point(WorldTypes.PointKind.BENCH, place, place.direction_to(middle))


## Ob ein Kreis im Umriss liegt und nichts Aufgestelltes berührt.
static func _fits(
	place: Vector2, room: float, outline: PackedVector2Array, taken: PackedVector3Array
) -> bool:
	if not Geometry2D.is_point_in_polygon(place, outline):
		return false
	for other: Vector3 in taken:
		if place.distance_to(Vector2(other.x, other.y)) < room + other.z:
			return false
	for index: int in outline.size():
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
			place, outline[index - 1], outline[index]
		)
		if closest.distance_to(place) < room * 0.85:
			return false
	return true


## Neben mancher Bank steht ein Papierkorb, auch wenn ihn die Karte nicht kennt.
func _add_bench_baskets() -> void:
	const BESIDE: float = 1.25
	const OTHER: float = 12.0
	for point: WorldPoint in _points.points.duplicate():
		if point.kind != WorldTypes.PointKind.BENCH:
			continue
		var bench: Vector2 = Vector2(point.position.x, point.position.z)
		var place: Vector2 = bench + point.facing.orthogonal() * BESIDE
		var is_served: bool = hash(bench) % 100 > 55 or not is_clear(place, 0.3)
		for number: int in places.size():
			if kinds[number] == Fixture.Kind.BASKET:
				is_served = is_served or Vector2(places[number].x, places[number].y).distance_to(bench) < OTHER
		if not is_served:
			add(Fixture.Kind.BASKET, place, point.facing)
