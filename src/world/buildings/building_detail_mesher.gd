class_name BuildingDetailMesher
extends RefCounted
## Bauteile, die nur aus der Nähe zählen: Gewände, Fensterbänke, Eingänge, Rinnen und Fallrohre.
## Läden, Geländer und Dachzubehör setzt [BuildingFittings].

## Schmalere Podeste neben der Straße bleiben ohne Geländer, sonst käme niemand vorbei.
const RAILED_DEPTH: float = 0.75
## So tief ist das Podest vor einem Laden mindestens, selbst wenn es bis an die Fahrbahn reicht.
const LEAST_SHOP_LANDING: float = 0.6

const _STEP_HEIGHT: float = DoorSteps.HEIGHT
const _STEP_DEPTH: float = DoorSteps.DEPTH
const _LANDING_DEPTH: float = DoorSteps.LANDING
const _GUTTER_RADIUS: float = 0.065
const _ZINC: Color = Color(0.45, 0.46, 0.48)
const _SILL: Color = Color(0.8, 0.79, 0.76)
## Stufen aus Basaltlava, Beton, Granit und Kunststein.
const _STEPS: Array[Color] = [
	Color(0.4, 0.4, 0.41), Color(0.62, 0.61, 0.59), Color(0.54, 0.53, 0.52), Color(0.7, 0.66, 0.6),
]
const _SURROUND_WIDTH: float = 0.14

var canvas: DetailCanvas
## Beschriftungen in Kachelkoordinaten.
var labels: Array[LabelSpec] = []

var _index: WorldIndex
var _model: BuildingModel
var _style: BuildingStyle
var _shade: float
var _step_color: Color


func _init(origin: Vector3, index: WorldIndex) -> void:
	canvas = DetailCanvas.new(origin)
	_index = index


func add(model: BuildingModel) -> void:
	_model = model
	_style = model.style
	_shade = (model.building.variation & 0xFFF) / 4095.0
	if _style.kind == WorldTypes.BuildingKind.CANOPY:
		return
	_step_color = _STEPS[
		0 if _style.era == BuildingStyle.Era.OLD else 1 + (model.building.variation >> 4) % 3
	]
	var fittings: BuildingFittings = BuildingFittings.new(canvas, model)
	for panel: BuildingModel.WallPanel in model.panels:
		if panel.up.y < 0.99:
			continue
		match panel.kind:
			BuildingModel.Opening.WINDOW:
				_add_surround(panel)
				if _has_sill(panel):
					_add_sill(panel)
				fittings.add_window(panel)
			BuildingModel.Opening.DOOR:
				_add_surround(panel)
				_add_steps(panel)
				_add_porch(panel)
				fittings.add_door(panel)
			BuildingModel.Opening.SHOP:
				if panel.origin.y < _model.floor_height + 0.05:
					_add_steps(panel)
	if not model.building.trade.is_empty():
		var label: LabelSpec = TradeSign.add(canvas, model)
		if label != null:
			label.transform.origin -= canvas.origin
			labels.append(label)
	if _style.has_timber_frame:
		TimberFrame.add(canvas, model)
	if _style.is_tiled() and model.tower == null:
		for piece: RoofPiece in model.plan.pieces:
			_add_gutter(piece)
	fittings.add_roof()


static func _out_of(panel: BuildingModel.WallPanel) -> Vector3:
	return panel.right.cross(panel.up)


## Fasche aus Putz oder Gewände aus Stein; der Sturz ist etwas höher.
func _add_surround(panel: BuildingModel.WallPanel) -> void:
	if _style.surround == BuildingStyle.Surround.NONE or panel.size.y < 0.6 or panel.clearance < 0.2:
		return
	if (
		panel.origin.y > _model.floor_height + _style.eaves - 0.3
		and _style.gable_layer != _style.wall_layer
	):
		return
	var is_stone: bool = _style.surround == BuildingStyle.Surround.STONE
	var layer: BuildingStyle.Layer = (
		BuildingStyle.Layer.CONCRETE if is_stone else BuildingStyle.Layer.PLASTER
	)
	var depth: float = 0.028 if is_stone else 0.012
	var lintel: float = _SURROUND_WIDTH + (0.05 if is_stone else 0.0)
	var out: Vector3 = _out_of(panel) * depth
	var side: Vector3 = panel.right * _SURROUND_WIDTH * 0.5
	for x: float in [-_SURROUND_WIDTH * 0.5, panel.size.x + _SURROUND_WIDTH * 0.5] as Array[float]:
		canvas.add_trim(
			panel.at(x, panel.size.y * 0.5), Basis(side, Vector3.UP * panel.size.y * 0.5, out),
			_style.surround_color, layer, _shade
		)
	canvas.add_trim(
		panel.at(panel.size.x * 0.5, panel.size.y + lintel * 0.5),
		Basis(panel.right * (panel.size.x * 0.5 + _SURROUND_WIDTH), Vector3.UP * lintel * 0.5, out),
		_style.surround_color, layer, _shade
	)


## Holz- und Blechwände haben keine Fensterbänke; im Fachwerk liegt dort ein Riegel.
func _has_sill(panel: BuildingModel.WallPanel) -> bool:
	if panel.size.y >= 2.0 or _style.wall_layer in [
		BuildingStyle.Layer.WOOD, BuildingStyle.Layer.SHEET_METAL
	]:
		return false
	var height: float = panel.origin.y - _model.floor_height
	if height > _style.eaves - 0.3 and _style.gable_layer != _style.wall_layer:
		return false
	return not _style.has_timber_frame or (_style.levels > 1 and height < _style.level_height)


func _add_sill(panel: BuildingModel.WallPanel) -> void:
	var is_stone: bool = _style.surround == BuildingStyle.Surround.STONE
	var reach: float = _SURROUND_WIDTH if is_stone else 0.05
	var half_height: float = 0.055 if is_stone else 0.018
	canvas.add_trim(
		panel.at(panel.size.x * 0.5, -half_height, 0.05),
		Basis(
			panel.right * (panel.size.x * 0.5 + reach), Vector3.UP * half_height, _out_of(panel) * 0.07
		),
		_style.surround_color if is_stone else _SILL, BuildingStyle.Layer.CONCRETE, _shade,
		SurfaceBuilder.FRONT | SurfaceBuilder.ABOVE
	)


## Podest vor der Tür, davor so viele Stufen, wie das Gelände verlangt.
func _add_steps(panel: BuildingModel.WallPanel) -> void:
	const HIGHEST: float = 4.2
	var out: Vector3 = _out_of(panel)
	var middle: Vector3 = panel.at(panel.size.x * 0.5, 0.0)
	var half: float = panel.size.x * 0.5 + 0.25
	var plan: DoorSteps = DoorSteps.before(_model, middle, panel.right, half)
	var drop: float = plan.drop
	if drop < 0.08 or drop > HIGHEST:
		return
	var steps: int = ceili(drop / _STEP_HEIGHT) - 1
	var bottom: float = -drop - 0.4
	if plan.goes_sideways:
		var least: float = 0.0 if _model.building.trade.is_empty() else LEAST_SHOP_LANDING
		_add_side_steps(panel, middle, half, clampf(plan.room, least, _LANDING_DEPTH), steps, bottom, plan.side)
		return
	var near: float = 0.0
	for step: int in steps + 1:
		var depth: float = _LANDING_DEPTH if step == 0 else _STEP_DEPTH
		var top: float = -0.02 - step * _STEP_HEIGHT
		if top <= bottom:
			return
		_add_step(
			middle + out * (near + depth * 0.5) + Vector3.UP * (top + bottom) * 0.5,
			Basis(panel.right * half, Vector3.UP * (top - bottom) * 0.5, out * depth * 0.5)
		)
		near += depth
	if steps >= 3:
		var edge: Vector3 = middle + panel.right * (half - 0.06)
		_add_handrail(
			edge + out * _LANDING_DEPTH, edge + out * (near - 0.1) + Vector3.DOWN * steps * _STEP_HEIGHT
		)


func _add_step(center: Vector3, basis: Basis) -> void:
	canvas.block(
		center, basis, _step_color, BuildingStyle.Layer.CONCRETE, _shade,
		SurfaceBuilder.BACK | SurfaceBuilder.BELOW
	)


func _add_handrail(from: Vector3, to: Vector3) -> void:
	const HEIGHT: float = 0.9
	var steel: Color = Color(0.2, 0.2, 0.21) if _shade < 0.5 else Color(0.62, 0.63, 0.64)
	canvas.tube(from + Vector3.UP * HEIGHT, to + Vector3.UP * HEIGHT, 0.02, 6, steel)
	canvas.tube(from + Vector3.UP * HEIGHT * 0.5, to + Vector3.UP * HEIGHT * 0.5, 0.01, 4, steel)
	var posts: int = maxi(1, ceili(from.distance_to(to) / 1.2))
	for post: int in posts + 1:
		var foot: Vector3 = from.lerp(to, float(post) / posts)
		canvas.tube(foot + Vector3.DOWN * 0.1, foot + Vector3.UP * HEIGHT, 0.016, 6, steel)


## Enge Straße: Die Stufen führen seitlich an der Wand hinab statt auf die Fahrbahn.
func _add_side_steps(
	panel: BuildingModel.WallPanel, middle: Vector3, half: float, depth: float, steps: int,
	bottom: float, side: float
) -> void:
	const LEAST_DEPTH: float = 0.25
	if depth < LEAST_DEPTH:
		return
	var out: Vector3 = _out_of(panel)
	var aside: Vector3 = panel.right * side
	var near: float = -half
	for step: int in steps + 1:
		var width: float = half * 2.0 if step == 0 else _STEP_DEPTH
		var top: float = -0.02 - step * _STEP_HEIGHT
		if top <= bottom:
			return
		_add_step(
			middle + aside * (near + width * 0.5) + out * depth * 0.5
			+ Vector3.UP * (top + bottom) * 0.5,
			Basis(panel.right * width * 0.5, Vector3.UP * (top - bottom) * 0.5, out * depth * 0.5)
		)
		near += width
	if steps < 3 or depth < RAILED_DEPTH:
		return
	var edge: Vector3 = middle + out * (depth - 0.06)
	var blind: Vector3 = aside * (0.06 - half)
	_add_handrail(middle + blind + out * 0.06, edge + blind)
	_add_handrail(edge + blind, edge + aside * half)
	_add_handrail(edge + aside * half, edge + aside * (near - 0.1) + Vector3.DOWN * steps * _STEP_HEIGHT)


func _add_porch(panel: BuildingModel.WallPanel) -> void:
	const DEPTH: float = 1.05
	const LEAST_DEPTH: float = 0.5
	if _style.porch == BuildingStyle.Porch.NONE:
		return
	var out: Vector3 = _out_of(panel)
	var half: float = panel.size.x * 0.5 + 0.38
	var top: Vector3 = panel.at(panel.size.x * 0.5, panel.size.y + 0.28)
	var depth: float = _model.overhang_before(top, out, DEPTH)
	if depth < LEAST_DEPTH:
		return
	match _style.porch:
		BuildingStyle.Porch.SLAB:
			canvas.block(
				top + out * depth * 0.5, Basis(panel.right * half, Vector3.UP * 0.05, out * depth * 0.5),
				Color(0.8, 0.79, 0.77), BuildingStyle.Layer.CONCRETE, _shade
			)
		BuildingStyle.Porch.GLASS:
			_add_glass_porch(panel, top, half, depth)
		BuildingStyle.Porch.TILED:
			_add_tiled_porch(panel, top, half, depth)


func _add_glass_porch(
	panel: BuildingModel.WallPanel, top: Vector3, half: float, depth: float
) -> void:
	var out: Vector3 = _out_of(panel)
	var steel: Color = Color(0.6, 0.61, 0.62) if _shade < 0.6 else Color(0.18, 0.18, 0.19)
	var center: Vector3 = top + out * depth * 0.5
	canvas.glass.add_box(
		center - canvas.origin, Basis(panel.right * half, Vector3.UP * 0.007, out * depth * 0.5)
	)
	canvas.painted_box(
		top + out * 0.015, Basis(panel.right * half, Vector3.UP * 0.03, out * 0.015), steel
	)
	for side: float in [-0.75, 0.75] as Array[float]:
		var foot: Vector3 = top + panel.right * half * side
		canvas.tube(foot + Vector3.UP * 0.55, foot + out * depth * 0.85 + Vector3.UP * 0.01, 0.009, 5, steel)


## Kleines Pultdach auf zwei Kopfbändern, gedeckt wie das Haus.
func _add_tiled_porch(
	panel: BuildingModel.WallPanel, top: Vector3, half: float, depth: float
) -> void:
	const FALL: float = 0.42
	var out: Vector3 = _out_of(panel)
	var wood: Color = _style.trim_color if _style.trim_color.get_luminance() < 0.5 else BuildingStyle.WOODS[0]
	var high: Vector3 = top + Vector3.UP * FALL - canvas.origin
	var low: Vector3 = top + out * depth - canvas.origin
	var side: Vector3 = panel.right * half
	canvas.solid.add_quad(
		high - side, high + side, low + side, low - side,
		Rect2(0.0, depth * 1.08, half * 2.0, -depth * 1.08), _style.roof_color
	)
	canvas.finish(_style.roof_layer, _shade)
	var sheet: Vector3 = Vector3.DOWN * 0.09
	canvas.solid.add_quad(
		low - side + sheet, low + side + sheet, high + side + sheet, high - side + sheet,
		Rect2(0.0, 0.0, half * 2.0, depth), wood
	)
	canvas.solid.add_quad(low - side, low + side, low + side + sheet, low - side + sheet, Rect2(0, 0, 1, 0.09), wood)
	canvas.solid.add_quad(high + side, high + side + sheet, low + side + sheet, low + side, Rect2(0, 0, 0.09, 1), wood)
	canvas.solid.add_quad(low - side, low - side + sheet, high - side + sheet, high - side, Rect2(0, 0, 0.09, 1), wood)
	canvas.finish(BuildingStyle.Layer.WOOD, FencePanels.board(3))
	for end: float in [-0.8, 0.8] as Array[float]:
		var foot: Vector3 = top + side * end
		canvas.beam(
			foot + Vector3.DOWN * 0.5 + out * 0.04, foot + out * depth * 0.8 + Vector3.DOWN * 0.02,
			panel.right, Vector2(0.035, 0.045), wood, BuildingStyle.Layer.WOOD, FencePanels.board(6)
		)


func _add_gutter(piece: RoofPiece) -> void:
	var lowest: float = INF
	for point: Vector2 in piece.polygon:
		lowest = minf(lowest, piece.height_at(point))
	for index: int in piece.polygon.size():
		var a: Vector2 = piece.polygon[index - 1]
		var b: Vector2 = piece.polygon[index]
		if (
			piece.height_at(a) > lowest + 0.03 or piece.height_at(b) > lowest + 0.03
			or a.distance_to(b) < 1.0
		):
			continue
		var out: Vector2 = -piece.gradient.normalized()
		var height: float = _model.floor_height + _style.eaves + lowest
		var from: Vector3 = Vector3(a.x, height, a.y)
		var to: Vector3 = Vector3(b.x, height, b.y)
		_add_channel(from, to, Vector3(out.x, 0.0, out.y))
		_add_downpipe(from.lerp(to, 0.45 / from.distance_to(to)), Vector3(out.x, 0.0, out.y))


## Halbrunde Rinne vor der Traufkante.
func _add_channel(from: Vector3, to: Vector3, out: Vector3) -> void:
	const SEGMENTS: int = 5
	var center: Vector3 = out * _GUTTER_RADIUS - canvas.origin
	for segment: int in SEGMENTS:
		var ring: PackedVector3Array = []
		for edge: int in 2:
			var angle: float = PI * (segment + edge) / SEGMENTS
			ring.append((-out * cos(angle) + Vector3.DOWN * sin(angle)) * _GUTTER_RADIUS)
		var corners: PackedVector3Array = [
			from + center + ring[0], to + center + ring[0], to + center + ring[1], from + center + ring[1]
		]
		var normal: Vector3 = (corners[2] - corners[0]).cross(corners[1] - corners[0])
		if normal.dot(ring[0] + ring[1]) < 0.0:
			corners.reverse()
		canvas.paint.add_quad(
			corners[0], corners[1], corners[2], corners[3], Rect2(0.0, 0.0, 1.0, 1.0), _ZINC
		)


func _add_downpipe(at: Vector3, out: Vector3) -> void:
	const RADIUS: float = 0.045
	var wall: Vector3 = at - out * (_style.eave_reach - 0.08)
	# Wo Dachflächen aneinanderstoßen, endet eine Traufe über dem Haus statt vor seiner Wand.
	if Polygons.contains(_model.building.footprint, Vector2(wall.x, wall.z)):
		return
	var ground: float = _model.ground_at(Vector2(wall.x, wall.z)) - 0.1
	var top: float = at.y - 0.06
	if top - ground < 1.5:
		return
	var bend: Vector3 = Vector3(wall.x, top - 0.3, wall.z)
	var foot: Vector3 = Vector3(wall.x, ground, wall.z)
	canvas.add_pipe(at + out * _GUTTER_RADIUS + Vector3.DOWN * 0.06, bend, RADIUS, _ZINC)
	canvas.add_pipe(bend, foot, RADIUS, _ZINC)
	# Standrohr aus Gusseisen, darüber Rohrschellen.
	canvas.add_pipe(foot + Vector3.UP * 1.1, foot, RADIUS + 0.01, Color(0.24, 0.24, 0.25))
	var height: float = ground + 2.6
	while height < bend.y - 0.3:
		canvas.add_fitting(
			Vector3(wall.x, height, wall.z) - out * 0.03,
			Basis(out.cross(Vector3.UP) * 0.058, Vector3.UP * 0.016, out * 0.075), _ZINC * 0.85
		)
		height += 1.9
