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
	var balcony: bool = false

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


const _MARGIN: float = 0.7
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


static func create(source: BuildingData, world: WorldData, index: WorldIndex) -> BuildingModel:
	var model: BuildingModel = BuildingModel.new()
	model.building = source
	model._world = world
	model.style = BuildingStyle.create(source)
	model.floor_height = source.floor_height
	var style_used: BuildingStyle = model.style
	model.plan = RoofPlan.create(
		source.footprint, style_used.shape, style_used.slope, style_used.max_rise,
		style_used.eave_reach, style_used.verge_reach
	)
	model._find_neighbors(index)
	model._create_walls(index)
	model._plan_openings()
	model._plan_roof_details()
	return model


func ground_at(place: Vector2) -> float:
	return _world.height_at(place)


func _find_neighbors(index: WorldIndex) -> void:
	var bounds: Rect2 = building.bounds.grow(1.0)
	var home: Vector2i = WorldStreamer.tile_of(building.footprint[0])
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			for other: BuildingData in WorldIndex.items(index.buildings, home + Vector2i(x, y)):
				if other != building and bounds.intersects(other.bounds):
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
		var wall: Wall = Wall.new()
		wall.from = ring[corner]
		wall.to = ring[(corner + 1) % ring.size()]
		wall.length = wall.from.distance_to(wall.to)
		if wall.length < 0.05:
			continue
		wall.direction = (wall.to - wall.from) / wall.length
		wall.normal = Vector2(-wall.direction.y, wall.direction.x)
		walls.append(wall)
		var score: float = wall.normal.dot(toward) * minf(wall.length, 6.0)
		if wall.length < 2.4 or _is_blocked(wall, wall.length * 0.5, 1.0):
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


## Ob an dieser Wandstelle ein Nachbargebäude anschließt.
func _is_blocked(wall: Wall, along: float, height: float) -> bool:
	var probe: Vector2 = wall.point(along, 0.6)
	for other: BuildingData in _neighbors:
		var top: float = other.floor_height + other.levels * 2.7 + 0.8
		if top > floor_height + height and Geometry2D.is_point_in_polygon(probe, other.footprint):
			return true
	return false


func _add_panel(
	wall: Wall, kind: Opening, middle: float, bottom: float, width: float, height: float
) -> WallPanel:
	if (
		_is_blocked(wall, middle - width * 0.4, bottom)
		or _is_blocked(wall, middle + width * 0.4, bottom)
	):
		return null
	var panel: WallPanel = WallPanel.new()
	panel.kind = kind
	var place: Vector2 = wall.point(middle - width * 0.5)
	panel.origin = Vector3(place.x, floor_height + bottom, place.y)
	panel.right = Vector3(wall.direction.x, 0.0, wall.direction.y)
	panel.up = Vector3.UP
	panel.size = Vector2(width, height)
	panel.seed_value = style.between(0.0, 1.0)
	panels.append(panel)
	return panel


func _plan_openings() -> void:
	match building.kind:
		WorldTypes.BuildingKind.HOUSE, WorldTypes.BuildingKind.APARTMENTS:
			_plan_dwelling()
		WorldTypes.BuildingKind.GARAGE:
			_plan_garage()
		WorldTypes.BuildingKind.FARM, WorldTypes.BuildingKind.SHED:
			_plan_farm()
		WorldTypes.BuildingKind.INDUSTRIAL:
			_plan_industrial()
		WorldTypes.BuildingKind.PUBLIC:
			_plan_public()
		WorldTypes.BuildingKind.CHURCH:
			_plan_church()


func _bay_count(wall: Wall, pitch: float) -> int:
	var usable: float = wall.length - 2.0 * _MARGIN
	return 0 if usable < 0.7 else maxi(1, int(usable / pitch))


func _bay_center(wall: Wall, bay: int, count: int) -> float:
	return _MARGIN + (wall.length - 2.0 * _MARGIN) * (bay + 0.5) / count


func _plan_dwelling() -> void:
	var pitch: float = style.between(2.3, 3.1)
	var base: Vector2 = Vector2(style.between(1.05, 1.45), style.between(1.2, 1.4))
	var apartments: bool = building.kind == WorldTypes.BuildingKind.APARTMENTS
	for wall: Wall in walls:
		var count: int = _bay_count(wall, pitch)
		var door_bay: int = int(style.between(0.3, 0.7) * count) if wall.is_front else -1
		for bay: int in count:
			var middle: float = _bay_center(wall, bay, count)
			var room: float = (wall.length - 2.0 * _MARGIN) / count
			var choice: float = style.between(0.0, 1.0)
			var terrace: bool = (
				not wall.is_front and room > 2.5 and choice > (0.5 if apartments else 0.72)
			)
			for level: int in style.levels:
				_plan_dwelling_bay(wall, bay == door_bay, terrace, middle, level, base, room, choice)
	_plan_gable_windows()


func _plan_dwelling_bay(
	wall: Wall, is_door: bool, terrace: bool, middle: float, level: int, base: Vector2,
	room: float, choice: float
) -> void:
	var bottom: float = level * style.level_height
	if is_door and level == 0:
		var width: float = minf(style.between(1.05, 1.75), room - 0.2)
		_add_panel(wall, Opening.DOOR, middle, 0.0, maxf(width, 0.95), 2.15)
	elif terrace and (level == 0 or building.kind == WorldTypes.BuildingKind.APARTMENTS):
		var door: WallPanel = _add_panel(
			wall, Opening.WINDOW, middle, bottom + 0.05, minf(2.2, room - 0.3), 2.2
		)
		if door != null:
			door.balcony = level > 0
	elif choice < 0.07:
		return
	elif choice < 0.2:
		_add_panel(wall, Opening.WINDOW, middle, bottom + 1.35, minf(0.7, room - 0.2), 0.85)
	else:
		_add_panel(
			wall, Opening.WINDOW, middle, bottom + 2.25 - base.y, minf(base.x, room - 0.25), base.y
		)


func _plan_gable_windows() -> void:
	for gable: PackedVector3Array in plan.gables:
		if gable.size() != 3 or gable[1].y < 2.5:
			continue
		var from: Vector2 = Vector2(gable[0].x, gable[0].z)
		var to: Vector2 = Vector2(gable[2].x, gable[2].z)
		var wall: Wall = Wall.new()
		wall.from = from
		wall.to = to
		wall.length = from.distance_to(to)
		wall.direction = (to - from) / wall.length
		wall.normal = Vector2(-wall.direction.y, wall.direction.x)
		# Giebel im Inneren eines anderen Flügels bleiben unsichtbar.
		if Geometry2D.is_point_in_polygon(wall.point(wall.length * 0.5, 0.3), plan.ring):
			continue
		var bottom: float = style.eaves + 0.45
		if wall.length > 7.5 and gable[1].y > 3.4:
			for side: float in [-0.95, 0.95] as Array[float]:
				_add_panel(wall, Opening.WINDOW, wall.length * 0.5 + side, bottom, 1.0, 1.2)
		else:
			_add_panel(wall, Opening.WINDOW, wall.length * 0.5, bottom, 0.95, 1.1)


func _plan_garage() -> void:
	for wall: Wall in walls:
		if wall.is_front:
			var count: int = maxi(1, int(wall.length / 2.9))
			for bay: int in count:
				var room: float = wall.length / count
				_add_panel(
					wall, Opening.GARAGE_DOOR, room * (bay + 0.5), 0.0,
					clampf(room - 0.5, 1.6, 2.6), 2.1
				)
		elif wall.length > 5.0 and style.chance(0.4):
			_add_panel(wall, Opening.WINDOW, wall.length * 0.7, 1.4, 0.8, 0.6)


func _plan_farm() -> void:
	var is_shed: bool = building.kind == WorldTypes.BuildingKind.SHED
	for wall: Wall in walls:
		if wall.is_front:
			if is_shed or wall.length < 4.5:
				_add_panel(
					wall, Opening.DOOR, wall.length * 0.5, 0.0, minf(0.95, wall.length - 0.3),
					minf(1.95, style.eaves - 0.2)
				)
				continue
			var gates: int = maxi(1, int(wall.length / 9.0))
			for gate: int in gates:
				_add_panel(
					wall, Opening.GATE, wall.length * (gate + 0.5) / gates, 0.0,
					minf(3.6, wall.length - 1.0), minf(3.6, style.eaves - 0.5)
				)
		elif not is_shed:
			var count: int = _bay_count(wall, 4.2)
			for bay: int in count:
				if style.chance(0.65):
					_add_panel(
						wall, Opening.WINDOW, _bay_center(wall, bay, count), 1.7, 0.95, 0.7
					)


func _plan_industrial() -> void:
	for wall: Wall in walls:
		var count: int = _bay_count(wall, 5.0)
		for bay: int in count:
			var middle: float = _bay_center(wall, bay, count)
			var room: float = (wall.length - 2.0 * _MARGIN) / count
			if wall.is_front and bay % 2 == 1:
				_add_panel(wall, Opening.GATE, middle, 0.0, minf(3.6, room - 0.6), minf(4.0, style.eaves - 0.6))
				continue
			if wall.is_front and bay == 0:
				_add_panel(wall, Opening.SHOP, middle, 0.0, minf(3.2, room - 0.5), 2.5)
			for level: int in range(1 if wall.is_front and bay == 0 else 0, style.levels):
				if style.area > 1500.0 and not wall.is_front:
					continue
				_add_panel(
					wall, Opening.WINDOW, middle, level * style.level_height + 1.3,
					minf(3.6, room - 0.5), 1.1
				)


func _plan_public() -> void:
	for wall: Wall in walls:
		var count: int = _bay_count(wall, 2.7)
		for bay: int in count:
			var middle: float = _bay_center(wall, bay, count)
			for level: int in style.levels:
				if wall.is_front and level == 0 and bay == floori(count * 0.5):
					_add_panel(wall, Opening.SHOP, middle, 0.0, 2.2, 2.5)
				else:
					_add_panel(
						wall, Opening.WINDOW, middle, level * style.level_height + 0.85, 1.6, 1.75
					)


func _plan_church() -> void:
	var main: RoofPlan.Wing = plan.wings[0]
	_plan_tower(main)
	for wall: Wall in walls:
		var along_nave: bool = absf(wall.direction.dot(main.axis)) > 0.8
		if along_nave:
			var count: int = _bay_count(wall, 3.9)
			for bay: int in count:
				_add_panel(
					wall, Opening.ARCHED, _bay_center(wall, bay, count), style.eaves * 0.26,
					1.25, style.eaves * 0.56
				)
	# Das Portal liegt an der Turmseite.
	var entry: Wall = null
	var best: float = -INF
	for wall: Wall in walls:
		var score: float = wall.normal.dot((tower.center - main.center).normalized())
		if wall.length > 2.4 and score > best:
			best = score
			entry = wall
	if entry != null:
		floor_height = ground_at(entry.point(entry.length * 0.5, 0.6)) + 0.1
		_add_panel(entry, Opening.DOOR, entry.length * 0.5, 0.0, 1.7, 2.9)


func _plan_tower(main: RoofPlan.Wing) -> void:
	tower = Tower.new()
	tower.axis = main.axis
	var side: float = -1.0 if main.axis.x > 0.0 else 1.0
	var large: bool = style.area > 200.0
	tower.half_width = clampf(main.half_width * 0.55, 2.2, 3.4) if large else 0.6
	var reach: float = maxf(main.half_length - tower.half_width - (0.0 if large else 0.5), 0.0)
	tower.center = main.point(side * reach, 0.0)
	tower.bottom = 0.0 if large else style.eaves + main.rise - 1.0
	tower.top = style.eaves + main.rise + (tower.half_width * 2.6 if large else 1.5)
	tower.spire = tower.half_width * (5.2 if large else 4.2)
	if not large:
		return
	for step: int in 4:
		var out: Vector2 = tower.axis.rotated(step * PI * 0.5)
		var wall: Wall = Wall.new()
		wall.normal = out
		wall.direction = Vector2(out.y, -out.x)
		wall.length = tower.half_width * 2.0
		wall.from = tower.center + out * tower.half_width - wall.direction * tower.half_width
		wall.to = wall.from + wall.direction * wall.length
		for shift: float in [-0.75, 0.75] as Array[float]:
			_add_panel(wall, Opening.LOUVER, tower.half_width + shift, tower.top - 3.4, 0.95, 2.4)
		_add_panel(wall, Opening.CLOCK, tower.half_width, tower.top - 5.9, 1.9, 1.9)


func _plan_roof_details() -> void:
	if style.shape != WorldTypes.RoofShape.GABLED or plan.wings.is_empty() or tower != null:
		return
	var main: RoofPlan.Wing = plan.wings[0]
	if style.has_chimney:
		var at: Vector2 = main.point(main.half_length * style.between(-0.5, 0.5), 0.55)
		chimneys.append(Vector3(at.x, main.rise + style.between(0.7, 1.1), at.y))
	if building.kind not in [WorldTypes.BuildingKind.HOUSE, WorldTypes.BuildingKind.APARTMENTS]:
		return
	if main.rise < 2.6 or main.half_length < 3.0:
		return
	var south: float = 1.0 if main.across().y > 0.0 else -1.0
	var slope: float = main.rise / main.half_width
	if style.has_dormers and slope > 0.7:
		_plan_dormers(main, slope, -south if style.has_solar else south)
	if style.has_solar:
		_plan_solar(main, slope, south)
	elif not style.has_dormers and style.chance(0.6):
		_plan_skylights(main, slope, -south)


func _plan_dormers(main: RoofPlan.Wing, slope: float, side: float) -> void:
	var count: int = clampi(int(main.half_length / 2.6), 1, 3)
	for step: int in count:
		var dormer: Dormer = Dormer.new()
		dormer.width = 2.1
		dormer.out = main.across() * side
		var front: float = main.half_width - 0.9
		dormer.base = main.rise - slope * front
		dormer.height = 1.55
		dormer.roof_slope = 0.2
		dormer.depth = dormer.height / (slope - dormer.roof_slope)
		if dormer.depth > front - 0.2:
			return
		dormer.center = main.point(
			main.half_length * ((step + 0.5) / count * 2.0 - 1.0), side * front
		)
		if not Geometry2D.is_point_in_polygon(dormer.center, plan.ring):
			continue
		dormers.append(dormer)
		var wall: Wall = Wall.new()
		wall.normal = dormer.out
		wall.direction = Vector2(dormer.out.y, -dormer.out.x)
		wall.length = dormer.width
		wall.from = dormer.center - wall.direction * dormer.width * 0.5
		_add_panel(
			wall, Opening.WINDOW, dormer.width * 0.5, style.eaves + dormer.base + 0.38, 1.6, 1.02
		)


## Fläche auf dem Hauptdach; [param along] und [param down] ab Firstmitte.
func _add_roof_panel(
	main: RoofPlan.Wing, slope: float, side: float, kind: Opening, along: float, down: float,
	size: Vector2
) -> void:
	var out: Vector2 = main.across() * side
	var panel: WallPanel = WallPanel.new()
	panel.kind = kind
	panel.right = Vector3(out.y, 0.0, -out.x)
	panel.up = Vector3(-out.x, slope, -out.y).normalized()
	var run: float = down / sqrt(1.0 + slope * slope)
	var foot: Vector2 = main.center + out * run
	panel.origin = (
		Vector3(foot.x, floor_height + style.eaves + main.rise - run * slope + ROOF_LIFT, foot.y)
		+ panel.right * (along - size.x * 0.5) + panel.right.cross(panel.up) * 0.05
	)
	panel.size = size
	panel.seed_value = style.between(0.0, 1.0)
	panels.append(panel)


func _plan_solar(main: RoofPlan.Wing, slope: float, side: float) -> void:
	var length: float = main.half_width * sqrt(1.0 + slope * slope)
	var rows: int = clampi(int((length - 0.9) / 1.72), 0, 3)
	var columns: int = int((main.half_length * 2.0 - 1.2) / 1.06)
	columns = mini(columns, int(style.between(6.0, 14.0)))
	if rows > 0 and columns > 2 and plan.wings.size() == 1:
		_add_roof_panel(
			main, slope, side, Opening.SOLAR, 0.0, 0.45 + rows * 1.72, Vector2(columns * 1.06, rows * 1.72)
		)


func _plan_skylights(main: RoofPlan.Wing, slope: float, side: float) -> void:
	var length: float = main.half_width * sqrt(1.0 + slope * slope)
	for shift: float in [-0.45, 0.4] as Array[float]:
		_add_roof_panel(
			main, slope, side, Opening.SKYLIGHT, main.half_length * shift, length * 0.62,
			Vector2(0.94, 1.18)
		)
