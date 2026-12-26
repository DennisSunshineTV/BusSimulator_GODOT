class_name OpeningPlanner
extends RefCounted
## Verteilt Fenster, Türen und Tore auf die Wände eines Gebäudes. Wohnhäuser übernimmt
## [DwellingOpenings].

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

## Abstand der äußersten Achse von der Hausecke.
const MARGIN: float = 0.7

var _model: BuildingModel
var _style: BuildingStyle


func _init(model: BuildingModel) -> void:
	_model = model
	_style = model.style


func plan() -> void:
	match _style.kind:
		WorldTypes.BuildingKind.HOUSE, WorldTypes.BuildingKind.APARTMENTS:
			DwellingOpenings.new(self, _model).plan()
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
static func bay_count(wall: BuildingModel.Wall, pitch: float) -> int:
	const NARROWEST_ROOM: float = 1.75
	var usable: float = wall.length - 2.0 * MARGIN
	if usable < 0.7:
		return 0
	return clampi(roundi(usable / pitch), 1, maxi(1, int(usable / NARROWEST_ROOM)))


## Mitte einer von [param count] gleich breiten Achsen.
static func bay_center(wall: BuildingModel.Wall, bay: int, count: int) -> float:
	return MARGIN + (wall.length - 2.0 * MARGIN) * (bay + 0.5) / count


## Wand unter einem Giebel aus drei Punkten.
static func gable_wall(gable: PackedVector3Array) -> BuildingModel.Wall:
	return BuildingModel.Wall.between(
		Vector2(gable[0].x, gable[0].z), Vector2(gable[2].x, gable[2].z)
	)


## Schaufenster oder Ladentür. Das Merkmal lässt dahinter einen Verkaufsraum entstehen.
func add_shop(wall: BuildingModel.Wall, middle: float, bottom: float, size: Vector2) -> void:
	var panel: BuildingModel.WallPanel = _model.add_panel(
		wall, BuildingModel.Opening.SHOP, middle, bottom, size.x, size.y
	)
	if panel != null and _model.building.has_shop:
		panel.traits = 1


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
			var wall: BuildingModel.Wall = gable_wall(gable)
			_model.add_panel(
				wall, BuildingModel.Opening.GATE, wall.length * 0.5, _style.eaves + 0.3, 1.2, 1.5
			)


func _add_stable_openings(wall: BuildingModel.Wall) -> void:
	var count: int = bay_count(wall, 3.4)
	var door_bay: int = _style.weighted([1.0, 1.0, 1.0]) if count > 3 else -1
	for number: int in count:
		var middle: float = bay_center(wall, number, count)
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
		var count: int = bay_count(wall, 5.0)
		for bay: int in count:
			var middle: float = bay_center(wall, bay, count)
			var room: float = (wall.length - 2.0 * MARGIN) / count
			# An langen Hallen steigt der Hof mit, jedes Tor liegt auf seiner Höhe.
			var ground: float = _model.surface_at(wall.point(middle, 0.6)) - _model.floor_height + 0.04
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
				add_shop(wall, middle, ground, Vector2(minf(3.2, room - 0.5), 2.5))
				# Über den Schaufenstern großer Läden ist Platz für Vordach und Schild.
				if _model.building.has_shop:
					continue
			for level: int in range(1 if is_glazed else 0, _style.levels):
				var bottom: float = level * _style.level_height + SILL
				if _style.area > 1500.0 and not wall.is_front or bottom < ground + 0.6:
					continue
				_model.add_panel(
					wall, BuildingModel.Opening.WINDOW, middle, bottom, minf(3.6, room - 0.5), 1.1
				)


func _plan_public() -> void:
	for wall: BuildingModel.Wall in _model.walls:
		var count: int = bay_count(wall, 2.7)
		for bay: int in count:
			var middle: float = bay_center(wall, bay, count)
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
