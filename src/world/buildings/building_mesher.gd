class_name BuildingMesher
extends RefCounted
## Baut Wände, Öffnungen und alles, was ein Haus von Weitem ausmacht; das Dach übernimmt
## [BuildingRoofMesher].

const _FOUNDATION: float = 0.7
## Oberkante für Wände, an denen kein Regen herunterläuft.
const _SHELTERED: float = 90.0

var solids: SurfaceBuilder:
	get: return _canvas.solids
var openings: SurfaceBuilder:
	get: return _canvas.openings

var _canvas: BuildingCanvas
var _roof: BuildingRoofMesher
var _model: BuildingModel
var _style: BuildingStyle


func _init(origin: Vector3) -> void:
	_canvas = BuildingCanvas.new(origin)


func add(model: BuildingModel) -> void:
	_model = model
	_style = model.style
	_canvas.begin(model)
	_roof = BuildingRoofMesher.new(_canvas, model)
	if model.building.kind == WorldTypes.BuildingKind.CANOPY:
		_add_canopy()
		return
	_add_walls()
	_roof.add()
	for stub: PackedVector2Array in model.plan.stubs:
		_add_stub(stub)
	for panel: BuildingModel.WallPanel in model.panels:
		_add_panel(panel)
	for chimney: Vector3 in model.chimneys:
		_add_chimney(chimney)
	for dormer: BuildingModel.Dormer in model.dormers:
		_add_dormer(dormer)
	if model.tower != null:
		_add_tower(model.tower)


func _add_walls() -> void:
	var bottom: float = _model.building.ground_height - _model.floor_height - _FOUNDATION
	var is_flat: bool = _style.shape == WorldTypes.RoofShape.FLAT
	var top: float = _style.eaves + (BuildingRoofMesher.PARAPET_HEIGHT if is_flat else 0.0)
	var along: float = 0.0
	for wall: BuildingModel.Wall in _model.walls:
		_canvas.quad(
			_canvas.place(wall.from, top), _canvas.place(wall.to, top),
			_canvas.place(wall.to, bottom), _canvas.place(wall.from, bottom),
			Rect2(along, top, wall.length, bottom - top),
			_style.wall_layer, _style.wall_color, _SHELTERED if _has_gable(wall) else top, _style.plinth
		)
		along += wall.length


## Unter einem Giebel tropft keine Traufe.
func _has_gable(wall: BuildingModel.Wall) -> bool:
	for gable: PackedVector3Array in _model.plan.gables:
		var from: Vector2 = Vector2(gable[0].x, gable[0].z)
		var to: Vector2 = Vector2(gable[-1].x, gable[-1].z)
		if from.distance_to(wall.from) + to.distance_to(wall.to) < 0.4:
			return true
	return false


## Strebepfeiler: gemauert bis unter die Traufe, oben schräg abgedeckt.
func _add_stub(stub: PackedVector2Array) -> void:
	const TALL: float = 0.8
	const FALL: float = 1.1
	var outline: PackedVector2Array = stub.duplicate()
	if Polygons.is_clockwise(outline) != Polygons.is_clockwise(_model.plan.ring):
		outline.reverse()
	var bottom: float = _model.building.ground_height - _model.floor_height - _FOUNDATION
	var tops: PackedVector3Array = []
	for point: Vector2 in outline:
		var away: float = INF
		for index: int in _model.plan.ring.size():
			away = minf(away, Geometry2D.get_closest_point_to_segment(
				point, _model.plan.ring[index - 1], _model.plan.ring[index]
			).distance_to(point))
		tops.append(Vector3(point.x, _style.eaves * TALL - away * FALL, point.y))
	var along: float = 0.0
	for index: int in outline.size():
		var from: Vector3 = tops[index]
		var to: Vector3 = tops[(index + 1) % outline.size()]
		var direction: Vector2 = (outline[(index + 1) % outline.size()] - outline[index]).normalized()
		var length: float = Vector2(to.x - from.x, to.z - from.z).length()
		var first: int = _canvas.solids.vertices.size()
		for corner: Vector3 in [
			from, to, Vector3(to.x, bottom, to.z), Vector3(from.x, bottom, from.z)
		] as Array[Vector3]:
			var is_far: bool = corner.x == to.x and corner.z == to.z
			_canvas.solids.add_vertex(
				_canvas.place(Vector2(corner.x, corner.z), corner.y), Vector3(direction.y, 0.0, -direction.x),
				Vector2(along + (length if is_far else 0.0), corner.y), _style.wall_color
			)
		_canvas.solids.add_triangle(first, first + 1, first + 2)
		_canvas.solids.add_triangle(first, first + 2, first + 3)
		_canvas.finish(_style.wall_layer, _SHELTERED, _style.plinth)
		along += length
	var triangles: PackedInt32Array = Polygons.triangulate(outline)
	for corner: int in range(0, triangles.size(), 3):
		var a: Vector3 = tops[triangles[corner]]
		var b: Vector3 = tops[triangles[corner + 1]]
		var c: Vector3 = tops[triangles[corner + 2]]
		var normal: Vector3 = (c - a).cross(b - a).normalized()
		if normal.y < 0.0:
			var swap: Vector3 = b
			b = c
			c = swap
			normal = -normal
		var first: int = _canvas.solids.vertices.size()
		for point: Vector3 in [a, b, c] as Array[Vector3]:
			_canvas.solids.add_vertex(
				_canvas.place(Vector2(point.x, point.z), point.y), normal, Vector2(point.x, point.z), _style.trim_color
			)
		_canvas.solids.add_triangle(first, first + 1, first + 2)
	_canvas.finish(BuildingStyle.Layer.CONCRETE)


func _add_panel(panel: BuildingModel.WallPanel) -> void:
	const OFFSET: float = 0.012
	var color: Color = Color(_style.wall_color, _style.frame / 7.0)
	var first: int = _canvas.openings.vertices.size()
	var normal: Vector3 = panel.right.cross(panel.up)
	for corner: Vector2 in [
		Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0)
	] as Array[Vector2]:
		var local: Vector2 = corner * panel.size
		_canvas.openings.add_vertex(panel.at(local.x, local.y, OFFSET) - _canvas.origin, normal, local, color)
		_canvas.openings.add_custom(Vector4(
			panel.size.x, panel.size.y, panel.kind + 16 * panel.traits, panel.seed_value
		))
	_canvas.openings.add_triangle(first, first + 1, first + 2)
	_canvas.openings.add_triangle(first, first + 2, first + 3)
	if panel.balcony:
		_add_balcony(panel)


func _add_balcony(panel: BuildingModel.WallPanel) -> void:
	var right: Vector3 = panel.right
	var out: Vector3 = right.cross(Vector3.UP)
	var half: float = panel.size.x * 0.5 + 0.55
	var middle: Vector3 = panel.at(panel.size.x * 0.5, 0.0) - _canvas.origin
	var depth: float = 0.75
	_canvas.box(
		middle + out * depth + Vector3.DOWN * 0.12,
		Basis(right * half, Vector3.UP * 0.09, out * depth),
		BuildingStyle.Layer.CONCRETE, Color(0.85, 0.85, 0.83)
	)
	if _style.railing != BuildingStyle.Railing.SOLID:
		return
	var parapet: Color = _style.wall_color * 0.94
	_canvas.box(
		middle + out * (depth * 2.0 - 0.05) + Vector3.UP * 0.45,
		Basis(right * half, Vector3.UP * 0.5, out * 0.05), BuildingStyle.Layer.PLASTER, parapet
	)
	for side: float in [-1.0, 1.0] as Array[float]:
		_canvas.box(
			middle + out * depth + right * side * (half - 0.05) + Vector3.UP * 0.45,
			Basis(right * 0.05, Vector3.UP * 0.5, out * depth), BuildingStyle.Layer.PLASTER, parapet
		)


func _add_chimney(top: Vector3) -> void:
	var axis: Vector2 = _model.plan.wings[0].axis
	var right: Vector3 = Vector3(axis.x, 0.0, axis.y)
	var out: Vector3 = right.cross(Vector3.UP)
	var half: float = 1.3
	var center: Vector3 = _canvas.place(Vector2(top.x, top.z), _style.eaves + top.y - half)
	# In Schiefergegenden sind auch die Schornsteinköpfe verschiefert.
	var layer: BuildingStyle.Layer = BuildingStyle.Layer.PLASTER
	var color: Color = _style.wall_color
	if _canvas.shade < 0.35 or _style.roof_layer == BuildingStyle.Layer.SLATE:
		layer = BuildingStyle.Layer.SLATE
		color = BuildingStyle.SLATE
	elif _canvas.shade < 0.75:
		layer = BuildingStyle.Layer.BRICK
		color = Color(0.86, 0.84, 0.82)
	_canvas.box(center, Basis(right * 0.3, Vector3.UP * half, out * 0.24), layer, color)
	_canvas.box(
		center + Vector3.UP * (half + 0.04), Basis(right * 0.36, Vector3.UP * 0.04, out * 0.3),
		BuildingStyle.Layer.CONCRETE, Color(0.8, 0.79, 0.77)
	)


func _add_dormer(dormer: BuildingModel.Dormer) -> void:
	var out: Vector2 = dormer.out
	var right: Vector2 = Vector2(out.y, -out.x)
	var half: float = dormer.width * 0.5
	var low: float = _style.eaves + dormer.base
	var high: float = low + dormer.height + BuildingModel.ROOF_LIFT
	var left_front: Vector2 = dormer.center - right * half
	var right_front: Vector2 = dormer.center + right * half
	var back: Vector2 = -out * dormer.depth
	var peak: float = high + dormer.roof_slope * dormer.depth
	_canvas.quad(
		_canvas.place(left_front, high), _canvas.place(right_front, high),
		_canvas.place(right_front, low), _canvas.place(left_front, low),
		Rect2(0.0, dormer.height, dormer.width, -dormer.height), _style.wall_layer, _style.wall_color
	)
	# Wangen als Dreiecke zwischen Front und Dachfläche.
	_canvas.quad(
		_canvas.place(left_front + back, peak), _canvas.place(left_front, high),
		_canvas.place(left_front, low), _canvas.place(left_front + back, peak),
		Rect2(0.0, 0.0, 1.0, 1.0), _style.roof_layer, _style.roof_color
	)
	_canvas.quad(
		_canvas.place(right_front, high), _canvas.place(right_front + back, peak),
		_canvas.place(right_front, low), _canvas.place(right_front, low),
		Rect2(0.0, 0.0, 1.0, 1.0), _style.roof_layer, _style.roof_color
	)
	var piece: RoofPiece = RoofPiece.new()
	var front: Vector2 = out * 0.25
	var wide: Vector2 = right * (half + 0.18)
	piece.polygon = [
		dormer.center - wide + back, dormer.center + wide + back,
		dormer.center + wide + front, dormer.center - wide + front
	]
	piece.gradient = -out * dormer.roof_slope
	piece.offset = dormer.base + dormer.height - piece.gradient.dot(dormer.center) + 0.06
	_roof.add_piece(piece)


func _add_tower(tower: BuildingModel.Tower) -> void:
	var bottom: float = tower.bottom
	if is_zero_approx(bottom):
		bottom = _model.building.ground_height - _model.floor_height - _FOUNDATION
	var half: float = tower.half_width
	var height: float = tower.top - bottom
	for step: int in 4:
		var out: Vector2 = tower.axis.rotated(step * PI * 0.5)
		var right: Vector2 = Vector2(out.y, -out.x)
		var left_corner: Vector2 = tower.center + (out - right) * half
		var right_corner: Vector2 = tower.center + (out + right) * half
		_canvas.quad(
			_canvas.place(left_corner, tower.top), _canvas.place(right_corner, tower.top),
			_canvas.place(right_corner, bottom), _canvas.place(left_corner, bottom),
			Rect2(step * half * 2.0, tower.top, half * 2.0, -height),
			_style.wall_layer, _style.wall_color, tower.top
		)
		var eave_left: Vector3 = _canvas.place(tower.center + (out - right) * (half + 0.22), tower.top - 0.05)
		var eave_right: Vector3 = _canvas.place(tower.center + (out + right) * (half + 0.22), tower.top - 0.05)
		var tip: Vector3 = _canvas.place(tower.center, tower.top + tower.spire)
		var normal: Vector3 = (eave_right - tip).cross(eave_left - tip).normalized()
		if normal.y < 0.0:
			normal = -normal
		var first: int = _canvas.solids.add_vertex(tip, normal, Vector2(0.0, tower.spire), _style.roof_color)
		_canvas.solids.add_vertex(eave_right, normal, Vector2(half, 0.0), _style.roof_color)
		_canvas.solids.add_vertex(eave_left, normal, Vector2(-half, 0.0), _style.roof_color)
		_canvas.solids.add_triangle(first, first + 1, first + 2)
		_canvas.finish(_style.roof_layer)
		# Unterseite des Dachüberstands.
		_canvas.quad(
			_canvas.place(right_corner, tower.top - 0.05), _canvas.place(left_corner, tower.top - 0.05),
			eave_left, eave_right, Rect2(0.0, 0.0, half * 2.0, 0.22),
			BuildingStyle.Layer.WOOD, Color(0.35, 0.33, 0.31)
		)


## Überdachung auf Stützen (Tankstelle, Carport, Unterstand).
func _add_canopy() -> void:
	const DEPTH: float = 0.35
	var ring: PackedVector2Array = _model.plan.ring
	var top: float = _style.eaves
	for wall: BuildingModel.Wall in _model.walls:
		_canvas.quad(
			_canvas.place(wall.from, top), _canvas.place(wall.to, top),
			_canvas.place(wall.to, top - DEPTH), _canvas.place(wall.from, top - DEPTH),
			Rect2(0.0, 0.0, wall.length, -DEPTH), BuildingStyle.Layer.CONCRETE, _style.wall_color
		)
		var posts: int = maxi(1, int(wall.length / 5.0))
		for post: int in posts:
			var at: Vector2 = wall.point(wall.length * post / posts + 0.35, -0.35)
			var low: float = _model.ground_at(at) - _model.floor_height - 0.3
			_canvas.box(
				_canvas.place(at, (top + low) * 0.5),
				Basis(Vector3.RIGHT * 0.07, Vector3.UP * (top - low) * 0.5, Vector3.BACK * 0.07),
				BuildingStyle.Layer.CONCRETE, Color(0.6, 0.61, 0.62)
			)
	_roof.add_flat(ring, top, true)
	_roof.add_flat(ring, top - DEPTH, false)
