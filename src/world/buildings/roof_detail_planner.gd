class_name RoofDetailPlanner
extends RefCounted
## Setzt Schornsteine, Gauben, Dachfenster und Solarflächen auf das Hauptdach, bei Kirchen den Turm.

var _model: BuildingModel
var _style: BuildingStyle


func _init(model: BuildingModel) -> void:
	_model = model
	_style = model.style


func plan() -> void:
	if (
		_style.shape != WorldTypes.RoofShape.GABLED or _model.plan.wings.is_empty()
		or _model.tower != null
	):
		return
	var main: RoofPlan.Wing = _model.plan.wings[0]
	if _style.has_chimney:
		var at: Vector2 = main.point(main.half_length * _style.between(-0.5, 0.5), 0.55)
		_model.chimneys.append(Vector3(at.x, main.rise + _style.between(0.7, 1.1), at.y))
	if _style.kind not in PlotPlanner.DWELLINGS or main.rise < 2.6 or main.half_length < 3.0:
		return
	var south: float = 1.0 if main.across().y > 0.0 else -1.0
	var slope: float = main.rise / main.half_width
	if _style.has_dormers and slope > 0.7:
		_plan_dormers(main, slope, -south if _style.has_solar else south)
	if _style.has_solar:
		_plan_solar(main, slope, south)
	elif not _style.has_dormers and _style.chance(0.6):
		_plan_skylights(main, slope, -south)


static func plan_tower(model: BuildingModel) -> void:
	var main: RoofPlan.Wing = model.plan.wings[0]
	var style: BuildingStyle = model.style
	var tower: BuildingModel.Tower = BuildingModel.Tower.new()
	model.tower = tower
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
		var wall: BuildingModel.Wall = BuildingModel.Wall.new()
		wall.normal = out
		wall.direction = Vector2(out.y, -out.x)
		wall.length = tower.half_width * 2.0
		wall.from = tower.center + out * tower.half_width - wall.direction * tower.half_width
		wall.to = wall.from + wall.direction * wall.length
		for shift: float in [-0.75, 0.75] as Array[float]:
			model.add_panel(
				wall, BuildingModel.Opening.LOUVER, tower.half_width + shift, tower.top - 3.4, 0.95, 2.4
			)
		model.add_panel(
			wall, BuildingModel.Opening.CLOCK, tower.half_width, tower.top - 5.9, 1.9, 1.9
		)


func _plan_dormers(main: RoofPlan.Wing, slope: float, side: float) -> void:
	var count: int = clampi(int(main.half_length / 2.6), 1, 3)
	for step: int in count:
		var dormer: BuildingModel.Dormer = BuildingModel.Dormer.new()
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
		if not Geometry2D.is_point_in_polygon(dormer.center, _model.plan.ring):
			continue
		_model.dormers.append(dormer)
		var wall: BuildingModel.Wall = BuildingModel.Wall.new()
		wall.normal = dormer.out
		wall.direction = Vector2(dormer.out.y, -dormer.out.x)
		wall.length = dormer.width
		wall.from = dormer.center - wall.direction * dormer.width * 0.5
		var window: BuildingModel.WallPanel = _model.add_panel(
			wall, BuildingModel.Opening.WINDOW, dormer.width * 0.5,
			_style.eaves + dormer.base + 0.38, 1.6, 1.02
		)
		if window != null:
			window.traits = OpeningPlanner.NARROW_SASH


## Fläche auf dem Hauptdach; [param along] und [param down] ab Firstmitte.
func _add_roof_panel(
	main: RoofPlan.Wing, slope: float, side: float, kind: BuildingModel.Opening, along: float,
	down: float, size: Vector2
) -> void:
	var out: Vector2 = main.across() * side
	var panel: BuildingModel.WallPanel = BuildingModel.WallPanel.new()
	panel.kind = kind
	panel.right = Vector3(out.y, 0.0, -out.x)
	panel.up = Vector3(-out.x, slope, -out.y).normalized()
	var run: float = down / sqrt(1.0 + slope * slope)
	var foot: Vector2 = main.center + out * run
	panel.origin = (
		Vector3(
			foot.x,
			_model.floor_height + _style.eaves + main.rise - run * slope + BuildingModel.ROOF_LIFT, foot.y
		)
		+ panel.right * (along - size.x * 0.5) + panel.right.cross(panel.up) * 0.05
	)
	panel.size = size
	panel.seed_value = _style.between(0.0, 1.0)
	_model.panels.append(panel)


func _plan_solar(main: RoofPlan.Wing, slope: float, side: float) -> void:
	var length: float = main.half_width * sqrt(1.0 + slope * slope)
	var rows: int = clampi(int((length - 0.9) / 1.72), 0, 3)
	var columns: int = int((main.half_length * 2.0 - 1.2) / 1.06)
	columns = mini(columns, int(_style.between(6.0, 14.0)))
	if rows > 0 and columns > 2 and _model.plan.wings.size() == 1:
		_add_roof_panel(
			main, slope, side, BuildingModel.Opening.SOLAR, 0.0, 0.45 + rows * 1.72,
			Vector2(columns * 1.06, rows * 1.72)
		)


func _plan_skylights(main: RoofPlan.Wing, slope: float, side: float) -> void:
	var length: float = main.half_width * sqrt(1.0 + slope * slope)
	for shift: float in [-0.45, 0.4] as Array[float]:
		_add_roof_panel(
			main, slope, side, BuildingModel.Opening.SKYLIGHT, main.half_length * shift, length * 0.62,
			Vector2(0.94, 1.18)
		)
