class_name OpeningPlanner
extends RefCounted
## Verteilt Fenster, Türen und Tore auf die Wände eines Gebäudes. Übereinander liegende
## Geschosse teilen sich dieselben Achsen.

## Nutzung einer Fensterachse, in allen Geschossen gleich.
enum Use { BLANK, REGULAR, WIDE, SMALL, TALL }

## Merkmale eines Fensters, siehe opening.gdshader.
const MUNTINS: int = 1
const ROLLER: int = 2
const NARROW_SASH: int = 4
## Bauarten von Toren.
const BOARDS: int = 0
const LYING_RIBS: int = 1
const STANDING_RIBS: int = 2

## Oberkante von Schaufenstern und Ladentüren.
const SHOP_HEAD: float = 2.3

const _MARGIN: float = 0.7
## Oberkante gewöhnlicher Fenster über dem Fußboden.
const _HEAD: float = 2.25


## Senkrechte Achse mit Öffnungen in jedem Geschoss.
class Bay:
	extends RefCounted
	var wall: BuildingModel.Wall
	var middle: float
	var room: float
	var use: Use
	var is_door: bool = false
	## Fenstertür zum Garten, darüber oft ein Balkon.
	var is_terrace: bool = false
	var has_balcony: bool = false


var _model: BuildingModel
var _style: BuildingStyle
var _traits: int = 0


func _init(model: BuildingModel) -> void:
	_model = model
	_style = model.style
	if _style.has_muntins:
		_traits |= MUNTINS
	if not _style.has_shutters and _style.era != BuildingStyle.Era.OLD:
		_traits |= ROLLER
	if _style.era == BuildingStyle.Era.OLD or _style.has_muntins:
		_traits |= NARROW_SASH


func plan() -> void:
	match _style.kind:
		WorldTypes.BuildingKind.HOUSE, WorldTypes.BuildingKind.APARTMENTS:
			_plan_dwelling()
		WorldTypes.BuildingKind.GARAGE:
			_plan_garage()
		WorldTypes.BuildingKind.SHED:
			_plan_shed()
		WorldTypes.BuildingKind.FARM:
			_plan_farm()
		WorldTypes.BuildingKind.INDUSTRIAL:
			_plan_industrial()
		WorldTypes.BuildingKind.PUBLIC:
			_plan_public()
		WorldTypes.BuildingKind.CHURCH:
			_plan_church()


## Zahl der Achsen, die [param pitch] am nächsten kommt.
func _bay_count(wall: BuildingModel.Wall, pitch: float) -> int:
	const NARROWEST_ROOM: float = 1.75
	var usable: float = wall.length - 2.0 * _MARGIN
	if usable < 0.7:
		return 0
	return clampi(roundi(usable / pitch), 1, maxi(1, int(usable / NARROWEST_ROOM)))


func _bay_center(wall: BuildingModel.Wall, bay: int, count: int) -> float:
	return _MARGIN + (wall.length - 2.0 * _MARGIN) * (bay + 0.5) / count


func _add_window(bay: Bay, bottom: float, width: float, height: float) -> BuildingModel.WallPanel:
	var panel: BuildingModel.WallPanel = _model.add_panel(
		bay.wall, BuildingModel.Opening.WINDOW, bay.middle, bottom, width, height
	)
	if panel != null:
		panel.traits = _traits
		panel.clearance = (bay.room - width) * 0.5
	return panel


## Schaufenster und Ladentür im Erdgeschoss der Straßenseite.
func _plan_shop_front(wall: BuildingModel.Wall) -> void:
	const PITCH: float = 2.7
	const SILL: float = 0.38
	var count: int = _bay_count(wall, PITCH)
	var room: float = (wall.length - 2.0 * _MARGIN) / maxi(count, 1)
	var door: int = mini(int(_style.between(0.2, 0.8) * count), count - 1)
	for bay: int in count:
		var middle: float = _bay_center(wall, bay, count)
		if bay == door:
			_add_shop(wall, middle, 0.0, Vector2(minf(1.5, room - 0.25), SHOP_HEAD))
		else:
			_add_shop(wall, middle, SILL, Vector2(room - 0.3, SHOP_HEAD - SILL))


## Schaufenster oder Ladentür. Das Merkmal lässt dahinter einen Verkaufsraum entstehen.
func _add_shop(wall: BuildingModel.Wall, middle: float, bottom: float, size: Vector2) -> void:
	var panel: BuildingModel.WallPanel = _model.add_panel(
		wall, BuildingModel.Opening.SHOP, middle, bottom, size.x, size.y
	)
	if panel != null and _model.building.has_shop:
		panel.traits = 1


func _plan_dwelling() -> void:
	for wall: BuildingModel.Wall in _model.walls:
		var is_shop: bool = _model.building.has_shop and wall.is_front
		if is_shop:
			_plan_shop_front(wall)
		var count: int = _bay_count(wall, _style.pitch)
		var door_bay: int = int(_style.between(0.3, 0.7) * count) if wall.is_front else -1
		for number: int in count:
			var bay: Bay = Bay.new()
			bay.wall = wall
			bay.middle = _bay_center(wall, number, count)
			bay.room = (wall.length - 2.0 * _MARGIN) / count
			bay.is_door = number == door_bay
			bay.use = _choose_use(wall.is_front)
			if not wall.is_front and bay.room > 2.4:
				bay.is_terrace = _style.chance(_terrace_share())
				bay.has_balcony = bay.is_terrace and (
					_style.kind == WorldTypes.BuildingKind.APARTMENTS or _style.chance(0.4)
				)
			for level: int in range(1 if is_shop else 0, _style.levels):
				_plan_bay(bay, level)
			if not bay.is_door and not is_shop and _style.plinth > -50.0:
				_add_cellar_window(bay)
	_plan_gable_windows(minf(_style.window.x, 1.05), minf(_style.window.y, 1.3))


func _terrace_share() -> float:
	if _style.kind == WorldTypes.BuildingKind.APARTMENTS:
		return 0.5
	match _style.era:
		BuildingStyle.Era.OLD:
			return 0.07
		BuildingStyle.Era.MODERN:
			return 0.45
	return 0.28


func _choose_use(is_front: bool) -> Use:
	# Fensterlose Achsen gibt es nur abseits der Straße.
	var weights: Array[float] = [0.05, 0.62, 0.15, 0.18, 0.0]
	match _style.era:
		BuildingStyle.Era.OLD:
			# Alte Fronten sind regelmäßig, Seitenwände oft fast blind.
			weights = [0.36, 0.56, 0.0, 0.08, 0.0]
			if is_front:
				weights = [0.0, 0.97, 0.0, 0.03, 0.0]
		BuildingStyle.Era.LATE:
			weights = [0.06, 0.56, 0.18, 0.2, 0.0]
		BuildingStyle.Era.MODERN:
			weights = [0.08, 0.4, 0.2, 0.13, 0.19]
	if is_front:
		weights[Use.BLANK] = 0.0
	return _style.weighted(weights) as Use


func _plan_bay(bay: Bay, level: int) -> void:
	var bottom: float = level * _style.level_height
	if bay.is_door and level == 0:
		_add_front_door(bay)
		return
	if bay.is_terrace and (level == 0 or bay.has_balcony):
		var door: BuildingModel.WallPanel = _add_window(
			bay, bottom + 0.05, minf(2.2, bay.room - 0.3), 2.2
		)
		if door != null:
			door.balcony = level > 0
		return
	var size: Vector2 = _style.window
	match bay.use:
		Use.BLANK:
			return
		Use.WIDE:
			size.x = 2.3
		Use.SMALL:
			size = Vector2(0.7, 0.85)
		Use.TALL:
			_add_window(bay, bottom + 0.05, minf(1.15, bay.room - 0.3), 2.2)
			return
	_add_window(bay, bottom + _HEAD - size.y, minf(size.x, bay.room - 0.3), size.y)


func _add_front_door(bay: Bay) -> void:
	var is_old: bool = _style.era == BuildingStyle.Era.OLD
	var width: float = _style.between(0.98, 1.15) if is_old else _style.between(1.05, 1.75)
	var height: float = 2.5 if is_old and _style.level_height > 2.6 else 2.15
	var door: BuildingModel.WallPanel = _model.add_panel(
		bay.wall, BuildingModel.Opening.DOOR, bay.middle, 0.0, clampf(width, 0.95, bay.room - 0.2),
		height
	)
	if door == null:
		return
	door.clearance = (bay.room - door.size.x) * 0.5
	match _style.era:
		BuildingStyle.Era.OLD:
			door.traits = 0
		BuildingStyle.Era.MODERN:
			door.traits = 1
		_:
			door.traits = _style.weighted([0.15, 0.2, 0.3, 0.35])


## Kellerfenster im Sockel, wo das Haus hoch genug aus dem Boden ragt.
func _add_cellar_window(bay: Bay) -> void:
	const TOP: float = -0.2
	const HEIGHT: float = 0.42
	var ground: float = _model.ground_at(bay.wall.point(bay.middle, 0.5)) - _model.floor_height
	if ground > TOP - HEIGHT - 0.12 or not _style.chance(0.6):
		return
	var window: BuildingModel.WallPanel = _add_window(bay, TOP - HEIGHT, 0.8, HEIGHT)
	if window != null:
		window.traits = 0
		window.clearance = 0.0


func _plan_gable_windows(width: float, height: float) -> void:
	for gable: PackedVector3Array in _model.plan.gables:
		if gable.size() != 3 or gable[1].y < 2.5:
			continue
		var bay: Bay = Bay.new()
		bay.wall = _gable_wall(gable)
		bay.room = width + 0.9
		# Giebel im Inneren eines anderen Flügels bleiben unsichtbar.
		if Geometry2D.is_point_in_polygon(
			bay.wall.point(bay.wall.length * 0.5, 0.3), _model.plan.ring
		):
			continue
		var bottom: float = _style.eaves + 0.45
		if bay.wall.length > 7.5 and gable[1].y > 3.4:
			for side: float in [-0.5, 0.5] as Array[float]:
				bay.middle = bay.wall.length * 0.5 + side * (width + 0.9)
				_add_window(bay, bottom, width, height)
		else:
			bay.middle = bay.wall.length * 0.5
			_add_window(bay, bottom, width, height)


static func _gable_wall(gable: PackedVector3Array) -> BuildingModel.Wall:
	return BuildingModel.Wall.between(
		Vector2(gable[0].x, gable[0].z), Vector2(gable[2].x, gable[2].z)
	)


func _plan_garage() -> void:
	var look: int = [LYING_RIBS, STANDING_RIBS, BOARDS][_style.weighted([0.55, 0.3, 0.15])]
	for wall: BuildingModel.Wall in _model.walls:
		if wall.is_front:
			var count: int = maxi(1, int(wall.length / 2.9))
			for bay: int in count:
				var room: float = wall.length / count
				var gate: BuildingModel.WallPanel = _model.add_panel(
					wall, BuildingModel.Opening.GARAGE_DOOR, room * (bay + 0.5), 0.0,
					clampf(room - 0.5, 1.6, 2.6), 2.1
				)
				if gate != null:
					gate.traits = look
		elif wall.length > 5.0 and _style.chance(0.4):
			_model.add_panel(wall, BuildingModel.Opening.WINDOW, wall.length * 0.7, 1.4, 0.8, 0.6)


func _plan_shed() -> void:
	for wall: BuildingModel.Wall in _model.walls:
		if wall.is_front:
			_add_small_door(wall)


func _add_small_door(wall: BuildingModel.Wall) -> void:
	var door: BuildingModel.WallPanel = _model.add_panel(
		wall, BuildingModel.Opening.GATE, wall.length * 0.5, 0.0, minf(0.95, wall.length - 0.3),
		minf(1.95, _style.eaves - 0.2)
	)
	if door != null:
		door.traits = BOARDS


func _plan_farm() -> void:
	for wall: BuildingModel.Wall in _model.walls:
		if wall.is_front and wall.length < 4.5:
			_add_small_door(wall)
		elif wall.is_front:
			var gates: int = maxi(1, int(wall.length / 9.0))
			for gate: int in gates:
				_model.add_panel(
					wall, BuildingModel.Opening.GATE, wall.length * (gate + 0.5) / gates, 0.0,
					minf(3.6, wall.length - 1.0), minf(3.6, _style.eaves - 0.5)
				)
		else:
			_add_stable_openings(wall)
	# Ladeluken zum Heuboden.
	for gable: PackedVector3Array in _model.plan.gables:
		if gable.size() == 3 and gable[1].y > 2.4 and _style.chance(0.7):
			var wall: BuildingModel.Wall = _gable_wall(gable)
			_model.add_panel(
				wall, BuildingModel.Opening.GATE, wall.length * 0.5, _style.eaves + 0.3, 1.2, 1.5
			)


func _add_stable_openings(wall: BuildingModel.Wall) -> void:
	var count: int = _bay_count(wall, 3.4)
	var door_bay: int = _style.weighted([1.0, 1.0, 1.0]) if count > 3 else -1
	for number: int in count:
		var middle: float = _bay_center(wall, number, count)
		if number == door_bay:
			_model.add_panel(wall, BuildingModel.Opening.GATE, middle, 0.0, 1.25, 2.1)
		elif _style.chance(0.75):
			var window: BuildingModel.WallPanel = _model.add_panel(
				wall, BuildingModel.Opening.WINDOW, middle, 1.5, 1.0, 0.75
			)
			if window != null:
				window.traits = MUNTINS


func _plan_industrial() -> void:
	const SILL: float = 1.3
	for wall: BuildingModel.Wall in _model.walls:
		var count: int = _bay_count(wall, 5.0)
		for bay: int in count:
			var middle: float = _bay_center(wall, bay, count)
			var room: float = (wall.length - 2.0 * _MARGIN) / count
			# An langen Hallen steigt der Hof mit, jedes Tor liegt auf seiner Höhe.
			var ground: float = _model.ground_at(wall.point(middle, 0.6)) - _model.floor_height + 0.04
			if _style.eaves - ground < 3.2:
				continue
			if wall.is_front and bay % 2 == 1 and not _model.building.has_shop:
				var gate: BuildingModel.WallPanel = _model.add_panel(
					wall, BuildingModel.Opening.GATE, middle, ground, minf(3.6, room - 0.6),
					minf(4.0, _style.eaves - 0.6 - ground)
				)
				if gate != null:
					gate.traits = LYING_RIBS
				continue
			var is_glazed: bool = wall.is_front and (bay == 0 or _model.building.has_shop)
			if is_glazed:
				_add_shop(wall, middle, ground, Vector2(minf(3.2, room - 0.5), 2.5))
			for level: int in range(1 if is_glazed else 0, _style.levels):
				var bottom: float = level * _style.level_height + SILL
				if _style.area > 1500.0 and not wall.is_front or bottom < ground + 0.6:
					continue
				_model.add_panel(
					wall, BuildingModel.Opening.WINDOW, middle, bottom, minf(3.6, room - 0.5), 1.1
				)


func _plan_public() -> void:
	for wall: BuildingModel.Wall in _model.walls:
		var count: int = _bay_count(wall, 2.7)
		for bay: int in count:
			var middle: float = _bay_center(wall, bay, count)
			for level: int in _style.levels:
				if wall.is_front and level == 0 and bay == floori(count * 0.5):
					_model.add_panel(wall, BuildingModel.Opening.SHOP, middle, 0.0, 2.2, 2.5)
				else:
					_model.add_panel(
						wall, BuildingModel.Opening.WINDOW, middle, level * _style.level_height + 0.85,
						1.6, 1.75
					)


func _plan_church() -> void:
	var main: RoofWing = _model.plan.wings[0]
	for wall: BuildingModel.Wall in _model.walls:
		if absf(wall.direction.dot(main.axis)) <= 0.8:
			continue
		for gap: Vector2 in _model.gaps_between_stubs(wall):
			var room: float = gap.y - gap.x
			var count: int = maxi(1, int(room / 3.9)) if room > 1.9 else 0
			for bay: int in count:
				_model.add_panel(
					wall, BuildingModel.Opening.ARCHED, gap.x + room * (bay + 0.5) / count,
					_style.eaves * 0.26, 1.25, _style.eaves * 0.56
				)
	# Das Portal liegt an der Turmseite.
	var entry: BuildingModel.Wall = null
	var best: float = -INF
	for wall: BuildingModel.Wall in _model.walls:
		var score: float = wall.normal.dot((_model.tower.center - main.center).normalized())
		if wall.length > 2.4 and score > best:
			best = score
			entry = wall
	if entry != null:
		_model.floor_height = _model.ground_at(entry.point(entry.length * 0.5, 0.6)) + 0.1
		_model.add_panel(entry, BuildingModel.Opening.DOOR, entry.length * 0.5, 0.0, 1.7, 2.9)
