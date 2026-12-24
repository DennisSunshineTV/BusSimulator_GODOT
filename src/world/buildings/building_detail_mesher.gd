class_name BuildingDetailMesher
extends RefCounted
## Bauteile, die nur aus der Nähe zählen: Fensterbänke, Rinnen, Fallrohre,
## Hauseingangsstufen und Vordächer.

const _STEP_HEIGHT: float = 0.17
const _STEP_DEPTH: float = 0.3
const _LANDING_DEPTH: float = 1.0
const _GUTTER_RADIUS: float = 0.065

var stone: SurfaceBuilder = SurfaceBuilder.new()
var metal: SurfaceBuilder = SurfaceBuilder.new()

var _origin: Vector3
var _index: WorldIndex
var _model: BuildingModel


func _init(origin: Vector3, index: WorldIndex) -> void:
	_origin = origin
	_index = index


func add(model: BuildingModel) -> void:
	_model = model
	if model.building.kind == WorldTypes.BuildingKind.CANOPY:
		return
	for panel: BuildingModel.WallPanel in model.panels:
		if panel.up.y < 0.99:
			continue
		match panel.kind:
			BuildingModel.Opening.WINDOW:
				if not _is_floor_length(panel):
					_add_sill(panel)
			BuildingModel.Opening.DOOR, BuildingModel.Opening.SHOP:
				_add_steps(panel)
				if panel.seed_value < 0.55 and model.building.kind == WorldTypes.BuildingKind.HOUSE:
					_add_canopy(panel)
	if model.style.roof_layer == BuildingStyle.Layer.ROOF_TILES and model.tower == null:
		for piece: RoofPlan.Piece in model.plan.pieces:
			_add_gutter(piece)


static func _is_floor_length(panel: BuildingModel.WallPanel) -> bool:
	return panel.size.y > 2.0


func _box(target: SurfaceBuilder, center: Vector3, basis: Basis) -> void:
	target.add_box(center - _origin, basis)


func _add_sill(panel: BuildingModel.WallPanel) -> void:
	var out: Vector3 = panel.right.cross(panel.up)
	_box(
		stone, panel.at(panel.size.x * 0.5, -0.02, 0.05),
		Basis(panel.right * (panel.size.x * 0.5 + 0.06), Vector3.UP * 0.02, out * 0.07)
	)


## Podest vor der Tür, davor so viele Stufen, wie das Gelände verlangt.
func _add_steps(panel: BuildingModel.WallPanel) -> void:
	var out: Vector3 = panel.right.cross(Vector3.UP)
	var middle: Vector3 = panel.at(panel.size.x * 0.5, 0.0)
	var half: float = panel.size.x * 0.5 + 0.25
	var foot: Vector3 = middle + out * 1.3
	var drop: float = middle.y - _model.ground_at(Vector2(foot.x, foot.z))
	if drop < 0.08 or drop > 2.5:
		return
	var steps: int = ceili(drop / _STEP_HEIGHT) - 1
	var room: float = _room_before(middle, out, _LANDING_DEPTH + steps * _STEP_DEPTH)
	var bottom: float = -drop - 0.4
	if room < _LANDING_DEPTH + steps * _STEP_DEPTH:
		_add_side_steps(panel, middle, half, minf(room, _LANDING_DEPTH), steps, bottom)
		return
	var near: float = 0.0
	for step: int in steps + 1:
		var depth: float = _LANDING_DEPTH if step == 0 else _STEP_DEPTH
		var top: float = -0.02 - step * _STEP_HEIGHT
		if top <= bottom:
			return
		_box(
			stone, middle + out * (near + depth * 0.5) + Vector3.UP * (top + bottom) * 0.5,
			Basis(panel.right * half, Vector3.UP * (top - bottom) * 0.5, out * depth * 0.5)
		)
		near += depth


## Freier Platz vor der Wand bis zum Fahrbahnrand, höchstens [param wanted] Meter.
func _room_before(middle: Vector3, out: Vector3, wanted: float) -> float:
	const PROBE: float = 0.25
	var nearest: RoadSpot = _index.road_spot(Vector2(middle.x, middle.z), 8.0)
	if (
		nearest == null
		or absf(nearest.offset) - nearest.geometry.segment.width * 0.5 - 0.2 > wanted
	):
		return wanted
	var room: float = 0.0
	while room < wanted:
		var place: Vector3 = middle + out * (room + PROBE)
		var spot: RoadSpot = _index.road_spot(Vector2(place.x, place.z), 8.0)
		if spot != null and absf(spot.offset) < spot.geometry.segment.width * 0.5 + 0.2:
			return room
		room += PROBE
	return wanted


## Enge Straße: Die Stufen führen seitlich an der Wand hinab statt auf die Fahrbahn.
func _add_side_steps(
	panel: BuildingModel.WallPanel, middle: Vector3, half: float, depth: float, steps: int,
	bottom: float
) -> void:
	if depth < 0.3:
		return
	var out: Vector3 = panel.right.cross(Vector3.UP)
	var near: float = -half
	for step: int in steps + 1:
		var width: float = half * 2.0 if step == 0 else _STEP_DEPTH
		var top: float = -0.02 - step * _STEP_HEIGHT
		if top <= bottom:
			return
		_box(
			stone,
			middle + panel.right * (near + width * 0.5) + out * depth * 0.5
			+ Vector3.UP * (top + bottom) * 0.5,
			Basis(panel.right * width * 0.5, Vector3.UP * (top - bottom) * 0.5, out * depth * 0.5)
		)
		near += width


func _add_canopy(panel: BuildingModel.WallPanel) -> void:
	var out: Vector3 = panel.right.cross(Vector3.UP)
	_box(
		metal, panel.at(panel.size.x * 0.5, panel.size.y + 0.25, 0.5),
		Basis(panel.right * (panel.size.x * 0.5 + 0.35), Vector3.UP * 0.035, out * 0.5)
	)


func _add_gutter(piece: RoofPlan.Piece) -> void:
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
		var height: float = _model.floor_height + _model.style.eaves + lowest
		var from: Vector3 = Vector3(a.x, height, a.y)
		var to: Vector3 = Vector3(b.x, height, b.y)
		_add_channel(from, to, Vector3(out.x, 0.0, out.y))
		_add_downpipe(from.lerp(to, 0.45 / from.distance_to(to)), Vector3(out.x, 0.0, out.y))


## Halbrunde Rinne vor der Traufkante.
func _add_channel(from: Vector3, to: Vector3, out: Vector3) -> void:
	const SEGMENTS: int = 5
	var center: Vector3 = out * _GUTTER_RADIUS
	for segment: int in SEGMENTS:
		var ring: PackedVector3Array = []
		for edge: int in 2:
			var angle: float = PI * (segment + edge) / SEGMENTS
			ring.append(center + (-out * cos(angle) + Vector3.DOWN * sin(angle)) * _GUTTER_RADIUS)
		var outward: Vector3 = (ring[0] + ring[1]) * 0.5 - center
		var corners: PackedVector3Array = [
			from + ring[0] - _origin, to + ring[0] - _origin,
			to + ring[1] - _origin, from + ring[1] - _origin
		]
		var normal: Vector3 = (corners[2] - corners[0]).cross(corners[1] - corners[0])
		if normal.dot(outward) < 0.0:
			corners.reverse()
		metal.add_quad(corners[0], corners[1], corners[2], corners[3], Rect2(0.0, 0.0, 1.0, 1.0))


func _add_downpipe(at: Vector3, out: Vector3) -> void:
	var reach: float = _model.style.eave_reach
	var wall: Vector3 = at - out * (reach - 0.08)
	var ground: float = _model.ground_at(Vector2(wall.x, wall.z)) - 0.1
	var top: float = at.y - 0.06
	if top - ground < 1.5:
		return
	var right: Vector3 = out.cross(Vector3.UP)
	var bend: Vector3 = wall + Vector3.UP * (top - 0.3 - wall.y)
	var start: Vector3 = at + out * _GUTTER_RADIUS + Vector3.UP * (top - at.y)
	var slant: Vector3 = start - bend
	var depth: Vector3 = right.cross(slant).normalized() * 0.04
	_box(metal, (start + bend) * 0.5, Basis(right * 0.04, slant * 0.5, depth))
	_box(
		metal, Vector3(wall.x, (bend.y + ground) * 0.5, wall.z),
		Basis(right * 0.04, Vector3.UP * (bend.y - ground) * 0.5, out * 0.04)
	)
