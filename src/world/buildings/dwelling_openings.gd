class_name DwellingOpenings
extends RefCounted
## Fenster und Türen von Wohnhäusern. Übereinander liegende Geschosse teilen sich dieselben Achsen.

## Nutzung einer Fensterachse, in allen Geschossen gleich.
enum Use { BLANK, REGULAR, WIDE, SMALL, TALL }

const _BALCONY_DEPTH: float = 1.5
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


var _planner: OpeningPlanner
var _model: BuildingModel
var _style: BuildingStyle
var _traits: int = 0


func _init(planner: OpeningPlanner, model: BuildingModel) -> void:
	_planner = planner
	_model = model
	_style = model.style
	if _style.has_muntins:
		_traits |= OpeningPlanner.MUNTINS
	if not _style.has_shutters and _style.era != BuildingStyle.Era.OLD:
		_traits |= OpeningPlanner.ROLLER
	if _style.era == BuildingStyle.Era.OLD or _style.has_muntins:
		_traits |= OpeningPlanner.NARROW_SASH


func plan() -> void:
	for wall: BuildingModel.Wall in _model.walls:
		var is_shop: bool = _model.building.has_shop and wall.is_front
		if is_shop:
			_plan_shop_front(wall)
		var count: int = OpeningPlanner.bay_count(wall, _style.pitch)
		var door_bay: int = int(_style.between(0.3, 0.7) * count) if wall.is_front else -1
		for number: int in count:
			var bay: Bay = Bay.new()
			bay.wall = wall
			bay.middle = OpeningPlanner.bay_center(wall, number, count)
			bay.room = (wall.length - 2.0 * OpeningPlanner.MARGIN) / count
			bay.is_door = number == door_bay
			bay.use = _choose_use(wall.is_front)
			if not wall.is_front and bay.room > 2.4:
				bay.is_terrace = _style.chance(_terrace_share())
				bay.has_balcony = bay.is_terrace and (
					_style.kind == WorldTypes.BuildingKind.APARTMENTS or _style.chance(0.4)
				) and _fits_balcony(bay)
			for level: int in range(1 if is_shop else 0, _style.levels):
				_plan_bay(bay, level)
			if not bay.is_door and not is_shop and _style.plinth > -50.0:
				_add_cellar_window(bay)
	_plan_gable_windows(minf(_style.window.x, 1.05), minf(_style.window.y, 1.3))


## Schaufenster und Ladentür im Erdgeschoss der Straßenseite.
func _plan_shop_front(wall: BuildingModel.Wall) -> void:
	const PITCH: float = 2.7
	const SILL: float = 0.38
	var count: int = OpeningPlanner.bay_count(wall, PITCH)
	var room: float = (wall.length - 2.0 * OpeningPlanner.MARGIN) / maxi(count, 1)
	var door: int = mini(int(_style.between(0.2, 0.8) * count), count - 1)
	# Die Tür rückt weiter, wo ein Nachbar die Wand verdeckt.
	for step: int in count:
		var next: int = (door + step) % count
		if not _is_covered(wall, OpeningPlanner.bay_center(wall, next, count)):
			door = next
			break
	for bay: int in count:
		var middle: float = OpeningPlanner.bay_center(wall, bay, count)
		if bay == door:
			_planner.add_shop(wall, middle, 0.0, Vector2(minf(1.5, room - 0.25), OpeningPlanner.SHOP_HEAD))
		else:
			_planner.add_shop(wall, middle, SILL, Vector2(room - 0.3, OpeningPlanner.SHOP_HEAD - SILL))


func _is_covered(wall: BuildingModel.Wall, middle: float) -> bool:
	const HALF_DOOR: float = 0.75
	return _model.is_blocked(wall, middle - HALF_DOOR, 0.0) or _model.is_blocked(wall, middle + HALF_DOOR, 0.0)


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


func _terrace_share() -> float:
	if _style.kind == WorldTypes.BuildingKind.APARTMENTS:
		return 0.5
	match _style.era:
		BuildingStyle.Era.OLD:
			return 0.07
		BuildingStyle.Era.MODERN:
			return 0.45
	return 0.28


## An einer Straßenecke bleibt neben mancher Seitenwand kein Platz für Balkone.
func _fits_balcony(bay: Bay) -> bool:
	var place: Vector2 = bay.wall.point(bay.middle)
	var out: Vector3 = Vector3(bay.wall.normal.x, 0.0, bay.wall.normal.y)
	var at: Vector3 = Vector3(place.x, _model.floor_height, place.y)
	return _model.overhang_before(at, out, _BALCONY_DEPTH) >= _BALCONY_DEPTH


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


func _add_window(bay: Bay, bottom: float, width: float, height: float) -> BuildingModel.WallPanel:
	var panel: BuildingModel.WallPanel = _model.add_panel(
		bay.wall, BuildingModel.Opening.WINDOW, bay.middle, bottom, width, height
	)
	if panel != null:
		panel.traits = _traits
		panel.clearance = (bay.room - width) * 0.5
	return panel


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
		bay.wall = OpeningPlanner.gable_wall(gable)
		bay.room = width + 0.9
		# Giebel im Inneren eines anderen Flügels bleiben unsichtbar.
		if Polygons.contains(
			_model.plan.ring, bay.wall.point(bay.wall.length * 0.5, 0.3)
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
