class_name PointBuilder
extends RefCounted
## Setzt Einzelobjekte: Bäume, Bänke, Laternen, Schilder und Masten.

const _TREE_ROW_SPACING: float = 9.0
const _LAMP_SPACING: float = 34.0
const _LAMP_CORNER_GAP: float = 1.1
const _BENCH_GAP: float = 0.8
## So weit vor der Kreuzung darf das Stoppschild in OSM eingetragen sein.
const _STOP_NODE_REACH: float = 25.0
## Objekte, die weder auf der Fahrbahn noch in Gebäuden stehen dürfen.
const _ROADSIDE_KINDS: Array[WorldTypes.PointKind] = [
	WorldTypes.PointKind.LAMP, WorldTypes.PointKind.GIVE_WAY, WorldTypes.PointKind.STOP_SIGN,
	WorldTypes.PointKind.CITY_LIMIT, WorldTypes.PointKind.BENCH, WorldTypes.PointKind.PRIORITY,
	WorldTypes.PointKind.SPEED_LIMIT, WorldTypes.PointKind.SPEED_END,
	WorldTypes.PointKind.STREET_NAME,
]

var points: Array[WorldPoint] = []
var houses: BuildingCollector
var roadside: RoadsideIndex

var _extract: OsmExtract
var _bounds: Rect2
var _ground: GroundBuilder


func _init(
	extract: OsmExtract, bounds: Rect2, around: BuildingCollector, roads: RoadsideIndex,
	ground: GroundBuilder
) -> void:
	_extract = extract
	_bounds = bounds
	houses = around
	roadside = roads
	_ground = ground


func collect() -> void:
	for id: int in _extract.node_tags:
		var tags: Dictionary = _extract.node_tags[id]
		var position: Vector2 = _extract.positions[id]
		if not _bounds.has_point(position):
			continue
		if tags.get("natural", "") == "tree":
			add_point(WorldTypes.PointKind.TREE, position, Vector2.ZERO)
		elif tags.get("amenity", "") == "bench":
			add_point(WorldTypes.PointKind.BENCH, position, roadside.toward_road(position))
		elif tags.get("power", "") == "tower":
			add_point(WorldTypes.PointKind.POWER_TOWER, position, Vector2.ZERO)
		elif tags.get("power", "") == "pole":
			add_point(WorldTypes.PointKind.POWER_POLE, position, Vector2.ZERO)
		elif tags.get("man_made", "") == "mast":
			add_point(WorldTypes.PointKind.RADIO_MAST, position, Vector2.ZERO)
		elif tags.get("highway", "") == "crossing":
			var type: String = tags.get("crossing", tags.get("crossing_ref", ""))
			add_point(WorldTypes.PointKind.CROSSING, position, roadside.direction_at(position), type)
		elif tags.get("traffic_sign", "") == "city_limit":
			_add_city_limit(position)
	for way: OsmExtract.Way in _extract.ways.values():
		if way.tag("natural") == "tree_row":
			for spot: Vector2 in _spaced(_extract.line_of(way), _TREE_ROW_SPACING):
				if _bounds.has_point(spot):
					add_point(WorldTypes.PointKind.TREE, spot, Vector2.ZERO)


## Straßenlaternen und Vorfahrtschilder entlang des Netzes.
func furnish_roads(segments: Array[RoadSegment]) -> void:
	for segment: RoadSegment in segments:
		if not segment.is_drivable() or segment.bridge:
			continue
		var town_road: bool = (
			segment.in_town
			and segment.road_class >= WorldTypes.RoadClass.MAIN
			and segment.road_class <= WorldTypes.RoadClass.LIVING
		)
		if segment.lit or town_road:
			_add_lamps(segment)
		if segment.yields_at_start:
			add_junction_sign(segment, true, _yield_kind(segment, true), 1.0)
		if segment.yields_at_end:
			add_junction_sign(segment, false, _yield_kind(segment, false), 1.0)


func add_point(
	kind: WorldTypes.PointKind, position: Vector2, facing: Vector2, text: String = ""
) -> void:
	if kind in _ROADSIDE_KINDS:
		position = beside_roads(
			position,
			_LAMP_CORNER_GAP if kind == WorldTypes.PointKind.LAMP else RoadsideIndex.CORNER_GAP,
			_BENCH_GAP if kind == WorldTypes.PointKind.BENCH else RoadsideIndex.ROADSIDE_GAP
		)
	elif kind in [WorldTypes.PointKind.TREE, WorldTypes.PointKind.RADIO_MAST]:
		position = roadside.off_roads(position)
	# Funkmasten auf Dächern lässt das Spiel weg.
	if kind == WorldTypes.PointKind.RADIO_MAST and houses.covers(position):
		return
	# Auch Vector2.INF: Neben der Straße ist dann kein Platz.
	if not _bounds.has_point(position):
		return
	var point: WorldPoint = WorldPoint.new()
	point.kind = kind
	point.position = Vector3(position.x, _ground.height_at(position), position.y)
	point.facing = facing
	point.text = text
	points.append(point)


## Wie [method RoadsideIndex.off_roads], aber nur außerhalb von Gebäuden.
func beside_roads(
	position: Vector2, corner_gap: float = RoadsideIndex.CORNER_GAP, gap: float = RoadsideIndex.ROADSIDE_GAP
) -> Vector2:
	var moved: Vector2 = roadside.off_roads(position, corner_gap, gap)
	return Vector2.INF if moved != Vector2.INF and houses.covers(moved) else moved


## Schild rechts der Fahrbahn, [param setback] Meter vor der Kreuzungsfläche. Zwischen Schildkante
## und Bordstein bleibt ein halber Meter für ausschwenkende Busse.
func add_junction_sign(
	segment: RoadSegment, at_start: bool, kind: WorldTypes.PointKind, setback: float
) -> void:
	const POLE_GAP: float = 0.95
	var points_in: PackedVector3Array = segment.points
	var trim: float = segment.start_trim if at_start else segment.end_trim
	var travelled: float = 0.0
	var count: int = points_in.size()
	for step: int in range(1, count):
		var a: Vector3 = points_in[step - 1 if at_start else count - step]
		var b: Vector3 = points_in[step if at_start else count - step - 1]
		var part: float = a.distance_to(b)
		if travelled + part >= trim + setback:
			var at: Vector3 = a.lerp(b, (trim + setback - travelled) / part)
			var outward: Vector2 = Vector2(b.x - a.x, b.z - a.z).normalized()
			# Rechts aus Sicht des auf die Kreuzung zufahrenden Fahrzeugs.
			var right: Vector2 = Vector2(outward.y, -outward.x)
			var half: float = RoadsideIndex.half_at(segment, Vector2(at.x, at.z))
			var position: Vector2 = Vector2(at.x, at.z) + right * (half + POLE_GAP)
			if houses.is_free(position, 0.3):
				add_point(kind, position, outward)
			return
		travelled += part


func _add_lamps(segment: RoadSegment) -> void:
	var flat: PackedVector2Array = []
	for point: Vector3 in segment.points:
		flat.append(Vector2(point.x, point.z))
	var on_right: bool = hash(segment.name) % 2 == 0
	for spot: Vector2 in _spaced(flat, _LAMP_SPACING, 9.0):
		var road: RoadsideIndex.Place = roadside.nearest(spot, 5.0)
		if road == null:
			continue
		var right: Vector2 = Vector2(-road.direction.y, road.direction.x)
		var side: Vector2 = right * (1.0 if on_right else -1.0)
		var walk: float = segment.sidewalk_right if on_right else segment.sidewalk_left
		# Am liebsten hinter dem Gehweg, damit ausschwenkende Busse vorbeikommen.
		for gap: float in [maxf(walk + 0.15, 0.9), maxf(walk - 0.25, 0.5)] as Array[float]:
			var position: Vector2 = spot + side * (RoadsideIndex.half_at(segment, spot) + gap)
			if houses.is_free(position, 0.4):
				add_point(WorldTypes.PointKind.LAMP, position, -side)
				break


func _add_city_limit(position: Vector2) -> void:
	var road: RoadsideIndex.Place = roadside.nearest(position)
	if road == null:
		return
	var direction: Vector2 = road.direction
	var village: String = ""
	var village_position: Vector2 = Vector2.ZERO
	var best: float = INF
	for id: int in _extract.node_tags:
		var tags: Dictionary = _extract.node_tags[id]
		if tags.get("place", "") == "village":
			var distance: float = _extract.positions[id].distance_to(position)
			if distance < best:
				best = distance
				village = tags.get("name", "")
				village_position = _extract.positions[id]
	# Fahrtrichtung in den Ort hinein; das Schild blickt dem Verkehr entgegen.
	if (village_position - road.center).dot(direction) < 0.0:
		direction = -direction
	var right: Vector2 = Vector2(-direction.y, direction.x)
	add_point(
		WorldTypes.PointKind.CITY_LIMIT,
		road.center + right * (RoadsideIndex.half_at(road.segment, road.center) + 1.6),
		-direction, village
	)


## Stoppschild, wo OSM eines verzeichnet, sonst „Vorfahrt gewähren“.
func _yield_kind(segment: RoadSegment, at_start: bool) -> WorldTypes.PointKind:
	var end: Vector3 = segment.points[0] if at_start else segment.points[-1]
	for id: int in _extract.node_tags:
		var tags: Dictionary = _extract.node_tags[id]
		if tags.get("highway", "") != "stop":
			continue
		var place: Vector2 = _extract.positions[id]
		if place.distance_to(Vector2(end.x, end.z)) > _STOP_NODE_REACH:
			continue
		for index: int in range(1, segment.points.size()):
			var a: Vector3 = segment.points[index - 1]
			var b: Vector3 = segment.points[index]
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
				place, Vector2(a.x, a.z), Vector2(b.x, b.z)
			)
			if closest.distance_to(place) < 1.0:
				return WorldTypes.PointKind.STOP_SIGN
	return WorldTypes.PointKind.GIVE_WAY


static func _spaced(
	line: PackedVector2Array, spacing: float, first: float = 0.0
) -> PackedVector2Array:
	var result: PackedVector2Array = []
	var next: float = first
	var travelled: float = 0.0
	for index: int in range(1, line.size()):
		var length: float = line[index - 1].distance_to(line[index])
		while next <= travelled + length and length > 0.0:
			result.append(line[index - 1].lerp(line[index], (next - travelled) / length))
			next += spacing
		travelled += length
	return result
