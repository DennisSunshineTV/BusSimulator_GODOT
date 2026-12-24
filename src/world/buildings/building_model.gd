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
		floor_height = ground_at(front.point(front.length * 0.5, 0.6)) + 0.06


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
		if top > floor_height + height and Geometry2D.is_point_in_polygon(probe, other.footprint):
			return true
	return false


## Setzt eine Öffnung um [param middle] in die Wand; [code]null[/code], wo ein Nachbar anschließt.
func add_panel(
	wall: Wall, kind: Opening, middle: float, bottom: float, width: float, height: float
) -> WallPanel:
	if (
		is_blocked(wall, middle - width * 0.4, bottom)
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
