class_name Ironwork
extends RefCounted
## Schachtdeckel, Straßenabläufe und Schieberkappen in Fahrbahn und Gehweg.

## Reihenfolge wie in ironwork.gdshader.
enum Kind { MANHOLE, GULLY, VALVE, HYDRANT, CABLE }


class Item:
	extends RefCounted
	var kind: Kind
	var place: Vector3
	## Nach rechts und in Fahrtrichtung, entlang der Fläche.
	var side: Vector3
	var ahead: Vector3
	## Zufallszahl von 0 bis 1 für die Bauart.
	var variation: float


## Halbe Abmessungen quer und längs. Um Deckel in der Fahrbahn liegt ein Kragen aus frischem Asphalt.
const HALVES: Dictionary[Kind, Vector2] = {
	Kind.MANHOLE: Vector2(0.62, 0.62), Kind.GULLY: Vector2(0.155, 0.25), Kind.VALVE: Vector2(0.11, 0.11),
	Kind.HYDRANT: Vector2(0.2, 0.15), Kind.CABLE: Vector2(0.38, 0.6),
}
const _HARD: Array[WorldTypes.Surface] = [
	WorldTypes.Surface.ASPHALT, WorldTypes.Surface.PAVING, WorldTypes.Surface.COBBLE,
	WorldTypes.Surface.CONCRETE
]

var items: Array[Item] = []

var _index: WorldIndex
var _kerbs: KerbPlan


static func plan(index: WorldIndex, tile: Vector2i) -> Ironwork:
	var result: Ironwork = Ironwork.new()
	result._index = index
	result._kerbs = index.kerb_plan(tile)
	for part: Vector3i in WorldIndex.items(index.roads, tile):
		var segment: RoadSegment = index.geometries[part.x].segment
		if (
			segment.in_town and segment.is_drivable() and not segment.bridge
			and segment.surface in _HARD
		):
			result._add_road(part)
	return result


func _add_road(part: Vector3i) -> void:
	var geometry: RoadGeometry = _index.geometries[part.x]
	var segment: RoadSegment = geometry.segment
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = hash([part.x, "Schacht"])
	# Kanal in der Mitte einer Fahrspur; auf schmalen Straßen in der Mitte der Fahrbahn.
	var sewer: float = 0.5 * signf(random.randf() - 0.5) if segment.lanes >= 2 else 0.0
	_scatter(part, Kind.MANHOLE, random, Vector2(38.0, 55.0), [Vector2(sewer, random.randf_range(-0.2, 0.2))])
	_scatter(part, Kind.VALVE, random, Vector2(17.0, 48.0), [
		Vector2(-1.0, 0.75), Vector2(-0.8, 0.6), Vector2(0.8, -0.6), Vector2(1.0, -0.75),
	])
	_scatter(part, Kind.HYDRANT, random, Vector2(80.0, 140.0), [Vector2(-0.9, 0.68), Vector2(0.9, -0.68)])
	for is_right: bool in [false, true] as Array[bool]:
		var side: float = 1.0 if is_right else -1.0
		var walk: float = segment.sidewalk_right if is_right else segment.sidewalk_left
		if walk <= 0.0:
			continue
		_scatter(part, Kind.GULLY, random, Vector2(24.0, 34.0), [Vector2(side, side * -0.155)])
		if walk >= 1.3:
			_scatter(part, Kind.CABLE, random, Vector2(60.0, 210.0), [Vector2(side, side * walk * 0.55)])


## Verteilt Teile über die ganze Straße; in die Kachel kommen nur die auf ihrem Abschnitt.
## [param lanes] nennt mögliche Lagen als Anteil der halben Fahrbahnbreite und Zugabe in Metern;
## so bleiben sie auch dort am Rand, wo sich die Straße aufweitet.
func _scatter(
	part: Vector3i, kind: Kind, random: RandomNumberGenerator, spacing: Vector2, lanes: PackedVector2Array
) -> void:
	var geometry: RoadGeometry = _index.geometries[part.x]
	var from: float = geometry.distances[part.y]
	var to: float = geometry.distances[part.z]
	var at: float = random.randf_range(0.2, 0.7) * spacing.x
	while at < geometry.length() - 1.0:
		var lane: Vector2 = lanes[random.randi_range(0, lanes.size() - 1)]
		var spread: float = random.randf()
		if at >= from and at < to:
			_place(part.x, kind, at, geometry.half_at(at) * lane.x + lane.y, spread)
		at += random.randf_range(spacing.x, spacing.y)


func _place(number: int, kind: Kind, distance: float, lateral: float, spread: float) -> void:
	const REACH: float = 0.35
	var geometry: RoadGeometry = _index.geometries[number]
	var item: Item = Item.new()
	item.kind = kind
	item.variation = spread
	item.place = geometry.sample(distance, lateral)
	var before: Vector3 = geometry.sample(distance - REACH, lateral)
	item.ahead = (geometry.sample(distance + REACH, lateral) - before).normalized()
	item.side = item.ahead.cross(Vector3.UP).normalized()
	if kind == Kind.CABLE:
		var beyond: float = absf(lateral) - geometry.half_at(distance)
		var walk: float = geometry.segment.sidewalk_right if lateral > 0.0 else geometry.segment.sidewalk_left
		if _kerbs.height_at(number, lateral > 0.0, distance) < 0.99:
			return
		item.place.y += RoadsideMesher.walk_height(walk, 1.0, beyond)
		item.side.y = 0.02 * signf(lateral)
	items.append(item)


func to_mesh(origin: Vector3) -> SurfaceBuilder:
	const LIFT: float = 0.005
	var target: SurfaceBuilder = SurfaceBuilder.new()
	for item: Item in items:
		var half: Vector2 = HALVES[item.kind]
		var normal: Vector3 = item.side.cross(item.ahead).normalized()
		var first: int = target.vertices.size()
		for corner: Vector2 in [
			Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)
		] as Array[Vector2]:
			var flat: Vector2 = corner * half
			target.add_vertex(
				item.place - origin + item.side * flat.x + item.ahead * flat.y + normal * LIFT, normal, flat,
				Color(item.kind * 0.1, item.variation, 0.0)
			)
		target.add_triangle(first, first + 1, first + 2)
		target.add_triangle(first, first + 2, first + 3)
	return target
