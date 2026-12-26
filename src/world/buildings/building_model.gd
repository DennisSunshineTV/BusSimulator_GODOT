class_name BuildingModel
extends RefCounted
## Fertig geplantes Gebäude: Stil, Dach und Lage aller Öffnungen. Daraus erzeugen
## [BuildingMesher] und [BuildingDetailMesher] die Geometrie.

## Werte entsprechen den Zweigen in opening.gdshader.
enum Opening { WINDOW, DOOR, GARAGE_DOOR, GATE, SHOP, ARCHED, SKYLIGHT, SOLAR, LOUVER, CLOCK }


## Rechteck auf einer Wand oder Dachfläche, Maße in Metern.
class WallPanel:
	extends RefCounted
	var kind: Opening
	## Linke untere Ecke, absolute Weltkoordinaten.
	var origin: Vector3
	var right: Vector3
	var up: Vector3
	var size: Vector2
	var seed_value: float
	## Merkmale oder Bauart, siehe opening.gdshader.
	var traits: int = 0
	var balcony: bool = false
	## Wand der Öffnung; [code]null[/code] auf dem Dach.
	var wall: Wall
	## Freie Wandbreite zu beiden Seiten.
	var clearance: float = 0.0

	func at(x: float, y: float, out: float = 0.0) -> Vector3:
		return origin + right * x + up * y + right.cross(up) * out


class Wall:
	extends RefCounted
	var from: Vector2
	var to: Vector2
	var direction: Vector2
	var normal: Vector2
	var length: float
	var is_front: bool = false

	static func between(from_point: Vector2, to_point: Vector2) -> Wall:
		var wall: Wall = Wall.new()
		wall.from = from_point
		wall.to = to_point
		wall.length = from_point.distance_to(to_point)
		wall.direction = (to_point - from_point) / maxf(wall.length, 0.001)
		wall.normal = Vector2(-wall.direction.y, wall.direction.x)
		return wall

	func point(along: float, out: float = 0.0) -> Vector2:
		return from + direction * along + normal * out


## Dachgaube mit Schleppdach; Lage auf dem Hauptflügel.
class Dormer:
	extends RefCounted
	var center: Vector2
	var out: Vector2
	var width: float
	var base: float
	var height: float
	var depth: float
	var roof_slope: float


## Turm mit Pyramidenhelm.
class Tower:
	extends RefCounted
	var center: Vector2
	var axis: Vector2
	var half_width: float
	var bottom: float
	var top: float
	var spire: float


const ROOF_LIFT: float = 0.1
## Diesen Abstand zur Fahrbahn halten Dächer, Vordächer, Markisen und Balkone ein, damit in engen
## Straßen kein Bus daran streift.
const _SIDE_CLEARANCE: float = 0.5

var building: BuildingData
var style: BuildingStyle
var plan: RoofPlan
var walls: Array[Wall] = []
var panels: Array[WallPanel] = []
var dormers: Array[Dormer] = []
var chimneys: PackedVector3Array = []
var tower: Tower
## Erdgeschossboden über Normalnull.
var floor_height: float

var _neighbors: Array[BuildingData] = []
var _world: WorldData
var _index: WorldIndex


static func create(source: BuildingData, world: WorldData, index: WorldIndex) -> BuildingModel:
	var model: BuildingModel = BuildingModel.new()
	model.building = source
	model._world = world
	model._index = index
	model.style = BuildingStyle.create(source, index.centrality(source.footprint[0]))
	model.floor_height = source.floor_height
	model._trim_eaves()
	var style_used: BuildingStyle = model.style
	model.plan = RoofPlan.create(
		source.footprint, style_used.shape, style_used.slope, style_used.max_rise,
		style_used.eave_reach, style_used.verge_reach
	)
	model._find_neighbors(index)
	model._create_walls(index)
	if model.style.kind == WorldTypes.BuildingKind.CHURCH:
		RoofDetailPlanner.plan_tower(model)
	OpeningPlanner.new(model).plan()
	RoofDetailPlanner.new(model).plan()
	return model


## Höhe des Bodens vor dem Gebäude, auf Höfen die der Decke.
func ground_at(place: Vector2) -> float:
	var height: float = _world.height_at(place)
	return height if _index.yard_at(place) == null else height + YardDeck.LIFT


## Wie [method ground_at], doch auf Gehwegen und Haltestellen zählt deren Pflaster statt des groben
## Geländes darunter.
func surface_at(place: Vector2) -> float:
	const NEAR: float = 9.0
	# Gleich dahinter fällt der Boden noch nicht ab.
	const BEHIND: float = 0.6
	var spot: RoadSpot = _index.road_spot(place, NEAR)
	var beyond: float = 0.0 if spot == null else absf(spot.offset) - spot.half()
	if spot == null or beyond < 0.0:
		return ground_at(place)
	var segment: RoadSegment = spot.geometry.segment
	var walk: float = segment.sidewalk_right if spot.offset > 0.0 else segment.sidewalk_left
	for platform: StopPlatform in WorldIndex.items(_index.platforms, WorldStreamer.tile_of(place)):
		if platform.number == spot.number and platform.side * spot.offset > 0.0:
			walk = maxf(walk, platform.width_at(spot.distance))
	if walk <= 0.0 or beyond > walk + BEHIND:
		return ground_at(place)
	# Die Absenkung vor Einfahrten hängt selbst von den Häusern ab; hier zählt der volle Bord.
	return maxf(ground_at(place), spot.at(0.0, 0.0).y + RoadsideMesher.walk_height(walk, 1.0, minf(beyond, walk)))


## An engen Straßen sind die Dachüberstände knapp. Hohe Dächer stören niemanden.
func _trim_eaves() -> void:
	const TALL: float = 4.4
	const SPACING: float = 5.0
	const LEAST: float = 0.06
	const SEARCH: float = 8.0
	var room: float = INF
	for corner: int in building.footprint.size():
		var from: Vector2 = building.footprint[corner - 1]
		var to: Vector2 = building.footprint[corner]
		var steps: int = maxi(1, ceili(from.distance_to(to) / SPACING))
		for step: int in steps:
			var spot: RoadSpot = _index.road_spot(from.lerp(to, step / float(steps)), SEARCH)
			if spot == null:
				continue
			var above: float = floor_height + style.eaves - spot.geometry.sample(spot.distance, 0.0).y
			if above < TALL:
				room = minf(room, absf(spot.offset) - spot.half() - _SIDE_CLEARANCE)
	style.eave_reach = minf(style.eave_reach, maxf(room, LEAST))
	style.verge_reach = minf(style.verge_reach, maxf(room, LEAST))


## Freier Platz vor einer Wand bis zum Fahrbahnrand, höchstens [param wanted] Meter.
func room_before(place: Vector3, out: Vector3, wanted: float) -> float:
	const PROBE: float = 0.25
	const MARGIN: float = 0.2
	# So weit bleibt auch in engen Gassen beiderseits der Mitte frei, damit ein Bus hindurchkommt.
	const LEAST_HALF: float = 1.75
	var nearest: RoadSpot = _index.road_spot(Vector2(place.x, place.z), 8.0)
	if nearest == null or absf(nearest.offset) - maxf(nearest.half() + MARGIN, LEAST_HALF) > wanted:
		return wanted
	var room: float = 0.0
	while room < wanted:
		var probe: Vector3 = place + out * (room + PROBE)
		var spot: RoadSpot = _index.road_spot(Vector2(probe.x, probe.z), 8.0)
		if spot != null and absf(spot.offset) < maxf(spot.half() + MARGIN, LEAST_HALF):
			return room
		room += PROBE
	return wanted


## Ob hier ein Fußweg auf anderer Höhe als [param place] verläuft.
func is_on_path(place: Vector3) -> bool:
	const MARGIN: float = 0.15
	const HIDDEN: float = 0.3
	const REACH: float = 3.0
	var path: RoadSpot = _index.road_spot(Vector2(place.x, place.z), REACH, WorldTypes.RoadClass.STEPS)
	return (
		path != null and not path.geometry.segment.is_drivable()
		and absf(path.offset) < path.half() + MARGIN and absf(path.at(0.0, 0.0).y - place.y) > HIDDEN
	)


## Ob an einer Stelle ein Nachbarhaus steht.
func is_beside_house(place: Vector2) -> bool:
	return _neighbors.any(
		func(other: BuildingData) -> bool: return Polygons.contains(other.footprint, place)
	)


## So weit darf etwas über Kopfhöhe vor die Wand ragen, höchstens [param wanted] Meter.
func overhang_before(place: Vector3, out: Vector3, wanted: float) -> float:
	return maxf(room_before(place, out, wanted + _SIDE_CLEARANCE) - _SIDE_CLEARANCE, 0.0)


func _find_neighbors(index: WorldIndex) -> void:
	for other: BuildingData in index.buildings_in(building.bounds.grow(1.0)):
		if other != building:
			_neighbors.append(other)


func _create_walls(index: WorldIndex) -> void:
	var ring: PackedVector2Array = plan.ring
	var center: Vector2 = Vector2.ZERO
	for point: Vector2 in ring:
		center += point / ring.size()
	var toward: Vector2 = index.direction_to_road(center)
	var front: Wall = null
	var best: float = -INF
	for corner: int in ring.size():
		var wall: Wall = Wall.between(ring[corner], ring[(corner + 1) % ring.size()])
		if wall.length < 0.05:
			continue
		walls.append(wall)
		var score: float = wall.normal.dot(toward) * minf(wall.length, 6.0)
		if wall.length < 2.4 or is_blocked(wall, wall.length * 0.5, 1.0):
			score -= 10.0
		if score > best:
			best = score
			front = wall
	if front == null:
		return
	front.is_front = true
	if building.kind not in [
		WorldTypes.BuildingKind.HOUSE, WorldTypes.BuildingKind.APARTMENTS,
		WorldTypes.BuildingKind.PUBLIC
	]:
		# Tore und Kirchenportale liegen ebenerdig.
		floor_height = surface_at(front.point(front.length * 0.5, 0.6)) + 0.06
	elif not building.trade.is_empty():
		_lift_shop(front)


## Am Hang läge die Ladentür sonst unter der Erde.
func _lift_shop(front: Wall) -> void:
	const HIDDEN: float = 0.2
	const MOST: float = 1.6
	var highest: float = -INF
	for share: float in [0.3, 0.5, 0.7] as Array[float]:
		for out: float in [0.4, 1.3] as Array[float]:
			highest = maxf(highest, surface_at(front.point(front.length * share, out)))
	if highest - floor_height > HIDDEN:
		floor_height = minf(highest + 0.04, floor_height + MOST)


## Freie Abschnitte einer Wand zwischen ihren Strebepfeilern, jeweils von–bis.
func gaps_between_stubs(wall: Wall) -> Array[Vector2]:
	const TOUCHING: float = 0.25
	var stubs: Array[Vector2] = []
	for stub: PackedVector2Array in plan.stubs:
		var span: Vector2 = Vector2(INF, -INF)
		for point: Vector2 in stub:
			if absf((point - wall.from).dot(wall.normal)) < TOUCHING:
				var along: float = (point - wall.from).dot(wall.direction)
				span = Vector2(minf(span.x, along), maxf(span.y, along))
		if span.y > 0.0 and span.x < wall.length:
			stubs.append(span)
	stubs.sort()
	var gaps: Array[Vector2] = []
	var from: float = 0.0
	for span: Vector2 in stubs:
		if span.x > from:
			gaps.append(Vector2(from, span.x))
		from = maxf(from, span.y)
	if wall.length > from:
		gaps.append(Vector2(from, wall.length))
	return gaps


## Ob an dieser Wandstelle ein Nachbargebäude anschließt.
func is_blocked(wall: Wall, along: float, height: float) -> bool:
	var probe: Vector2 = wall.point(along, 0.6)
	for other: BuildingData in _neighbors:
		var top: float = other.floor_height + other.levels * 2.7 + 0.8
		if top > floor_height + height and Polygons.contains(other.footprint, probe):
			return true
	return false


## Setzt eine Öffnung um [param middle] in die Wand; [code]null[/code], wo ein Nachbar anschließt oder
## die Wand zu kurz ist.
func add_panel(
	wall: Wall, kind: Opening, middle: float, bottom: float, width: float, height: float
) -> WallPanel:
	if (
		middle < width * 0.5
		or middle + width * 0.5 > wall.length
		or is_blocked(wall, middle - width * 0.4, bottom)
		or is_blocked(wall, middle + width * 0.4, bottom)
	):
		return null
	var panel: WallPanel = WallPanel.new()
	panel.kind = kind
	var place: Vector2 = wall.point(middle - width * 0.5)
	panel.origin = Vector3(place.x, floor_height + bottom, place.y)
	panel.right = Vector3(wall.direction.x, 0.0, wall.direction.y)
	panel.up = Vector3.UP
	panel.size = Vector2(width, height)
	panel.wall = wall
	panel.seed_value = style.between(0.0, 1.0)
	panels.append(panel)
	return panel
