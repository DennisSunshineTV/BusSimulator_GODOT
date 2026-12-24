class_name BuildingMesher
extends RefCounted
## Erzeugt Wände, Dächer und Öffnungen in Kachelkoordinaten.

const _ROOF_THICKNESS: float = 0.18
const _FOUNDATION: float = 0.7
const _PARAPET_HEIGHT: float = 0.35
const _PARAPET_WIDTH: float = 0.24
## Oberkante für Wände, an denen kein Regen herunterläuft.
const _SHELTERED: float = 90.0

var solids: SurfaceBuilder = SurfaceBuilder.new()
var openings: SurfaceBuilder = SurfaceBuilder.new()

var _origin: Vector3
var _model: BuildingModel
var _style: BuildingStyle
var _seed: float


func _init(origin: Vector3) -> void:
	_origin = origin


func add(model: BuildingModel) -> void:
	_model = model
	_style = model.style
	_seed = (model.building.variation & 0xFFF) / 4095.0
	if model.building.kind == WorldTypes.BuildingKind.CANOPY:
		_add_canopy()
		return
	_add_walls()
	_add_gables()
	_add_roof()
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


## Punkt mit Höhe über dem Erdgeschossboden, in Kachelkoordinaten.
func _place(flat: Vector2, height: float) -> Vector3:
	return Vector3(flat.x, _model.floor_height + height, flat.y) - _origin


func _quad(
	a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv: Rect2, layer: BuildingStyle.Layer,
	color: Color, top: float = 100.0, plinth: float = -100.0
) -> void:
	solids.add_quad(a, b, c, d, uv, color)
	_finish(layer, top, plinth)


## Ergänzt CUSTOM0 für alle zuletzt hinzugefügten Eckpunkte.
func _finish(layer: BuildingStyle.Layer, top: float = 100.0, plinth: float = -100.0) -> void:
	while solids.custom.size() < solids.vertices.size() * 4:
		solids.add_custom(Vector4(layer + (_style.weathering - 0.5) * 0.8, _seed, top, plinth))


func _box(center: Vector3, basis: Basis, layer: BuildingStyle.Layer, color: Color) -> void:
	solids.add_box(center, basis, color)
	_finish(layer)


func _add_walls() -> void:
	var bottom: float = _model.building.ground_height - _model.floor_height - _FOUNDATION
	var is_flat: bool = _style.shape == WorldTypes.RoofShape.FLAT
	var top: float = _style.eaves + (_PARAPET_HEIGHT if is_flat else 0.0)
	var along: float = 0.0
	for wall: BuildingModel.Wall in _model.walls:
		_quad(
			_place(wall.from, top), _place(wall.to, top),
			_place(wall.to, bottom), _place(wall.from, bottom),
			Rect2(along, top, wall.length, bottom - top),
			_style.wall_layer, _style.wall_color, _SHELTERED if _has_gable(wall) else top, _style.plinth
		)
		along += wall.length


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
		var first: int = solids.vertices.size()
		for corner: Vector3 in [
			from, to, Vector3(to.x, bottom, to.z), Vector3(from.x, bottom, from.z)
		] as Array[Vector3]:
			var is_far: bool = corner.x == to.x and corner.z == to.z
			solids.add_vertex(
				_place(Vector2(corner.x, corner.z), corner.y), Vector3(direction.y, 0.0, -direction.x),
				Vector2(along + (length if is_far else 0.0), corner.y), _style.wall_color
			)
		solids.add_triangle(first, first + 1, first + 2)
		solids.add_triangle(first, first + 2, first + 3)
		_finish(_style.wall_layer, _SHELTERED, _style.plinth)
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
		var first: int = solids.vertices.size()
		for point: Vector3 in [a, b, c] as Array[Vector3]:
			solids.add_vertex(
				_place(Vector2(point.x, point.z), point.y), normal, Vector2(point.x, point.z), _style.trim_color
			)
		solids.add_triangle(first, first + 1, first + 2)
	_finish(BuildingStyle.Layer.CONCRETE)


## Unter einem Giebel tropft keine Traufe.
func _has_gable(wall: BuildingModel.Wall) -> bool:
	for gable: PackedVector3Array in _model.plan.gables:
		var from: Vector2 = Vector2(gable[0].x, gable[0].z)
		var to: Vector2 = Vector2(gable[-1].x, gable[-1].z)
		if from.distance_to(wall.from) + to.distance_to(wall.to) < 0.4:
			return true
	return false


func _add_gables() -> void:
	for gable: PackedVector3Array in _model.plan.gables:
		var along: float = 0.0
		for step: int in gable.size() - 1:
			var a: Vector2 = Vector2(gable[step].x, gable[step].z)
			var b: Vector2 = Vector2(gable[step + 1].x, gable[step + 1].z)
			var width: float = a.distance_to(b)
			var direction: Vector2 = (b - a) / maxf(width, 0.001)
			var normal: Vector3 = Vector3(-direction.y, 0.0, direction.x)
			var first: int = solids.vertices.size()
			var low: float = _style.eaves
			for corner: Vector3 in [
				Vector3(a.x, low, a.y), Vector3(a.x, low + gable[step].y, a.y),
				Vector3(b.x, low + gable[step + 1].y, b.y), Vector3(b.x, low, b.y)
			] as Array[Vector3]:
				var flat: Vector2 = Vector2(corner.x, corner.z)
				solids.add_vertex(
					_place(flat, corner.y), normal,
					Vector2(along + a.distance_to(flat), corner.y), _style.gable_color
				)
			solids.add_triangle(first, first + 1, first + 2)
			solids.add_triangle(first, first + 2, first + 3)
			along += width
	_finish(_style.gable_layer)


func _add_roof() -> void:
	for piece: RoofPiece in _model.plan.pieces:
		_add_roof_piece(piece)
	for wing: RoofWing in _model.plan.wings:
		_add_ridge(wing)
	var is_flat: bool = _style.shape == WorldTypes.RoofShape.FLAT
	for area: PackedVector2Array in _model.plan.flat_areas:
		_add_flat(area, _style.eaves + (0.0 if is_flat else 0.06), true, not is_flat)
	if is_flat:
		_add_parapet()


func _add_roof_piece(piece: RoofPiece) -> void:
	var triangles: PackedInt32Array = Polygons.triangulate(piece.polygon)
	var count: int = piece.polygon.size()
	var normal: Vector3 = Vector3(-piece.gradient.x, 1.0, -piece.gradient.y).normalized()
	var right: Vector2 = Vector2(piece.gradient.y, -piece.gradient.x).normalized()
	var stretch: float = sqrt(1.0 + piece.gradient.length_squared())
	var uphill: Vector2 = piece.gradient.normalized()
	var top: int = solids.vertices.size()
	for face: int in 2:
		for point: Vector2 in piece.polygon:
			var height: float = (
				_style.eaves + piece.height_at(point) + BuildingModel.ROOF_LIFT
				- (_ROOF_THICKNESS if face == 1 else 0.0)
			)
			solids.add_vertex(
				_place(point, height), normal if face == 0 else -normal,
				Vector2(point.dot(right), point.dot(uphill) * stretch),
				_style.roof_color if face == 0 else _style.trim_color
			)
		_finish(_style.roof_layer if face == 0 else BuildingStyle.Layer.WOOD)
	for index: int in range(0, triangles.size(), 3):
		var a: int = triangles[index]
		var b: int = triangles[index + 1]
		var c: int = triangles[index + 2]
		var edge: Vector2 = piece.polygon[b] - piece.polygon[a]
		if edge.cross(piece.polygon[c] - piece.polygon[a]) < 0.0:
			var swap: int = b
			b = c
			c = swap
		solids.add_triangle(top + a, top + b, top + c)
		solids.add_triangle(top + count + a, top + count + c, top + count + b)
	_add_fascia(piece, top)


## Stirnbretter rund um das Dachstück, außer am First.
func _add_fascia(piece: RoofPiece, top: int) -> void:
	var count: int = piece.polygon.size()
	var turn: float = 0.0
	for index: int in count:
		turn += piece.polygon[index - 1].cross(piece.polygon[index])
	for index: int in count:
		var next: int = (index + 1) % count
		if piece.is_on_ridge(piece.polygon[index]) and piece.is_on_ridge(piece.polygon[next]):
			continue
		var from: int = index if turn < 0.0 else next
		var to: int = next if turn < 0.0 else index
		var a: Vector3 = solids.vertices[top + from]
		var b: Vector3 = solids.vertices[top + to]
		_quad(
			a, b, solids.vertices[top + count + to], solids.vertices[top + count + from],
			Rect2(0.0, 0.0, a.distance_to(b), -_ROOF_THICKNESS),
			BuildingStyle.Layer.CONCRETE, _style.trim_color
		)


## Anfang und Ende des Firsts, gemessen ab der Flügelmitte.
static func ridge_span(wing: RoofWing, style: BuildingStyle) -> Vector2:
	if wing.hipped:
		var half: float = maxf(wing.half_length - wing.half_width, 0.0)
		return Vector2(-half, half)
	return Vector2(
		-wing.half_length - (0.0 if wing.start_inside else style.verge_reach),
		wing.half_length + (0.0 if wing.end_inside else style.verge_reach)
	)


func _add_ridge(wing: RoofWing) -> void:
	if _style.shape == WorldTypes.RoofShape.SHED or not _style.is_tiled():
		return
	var span: Vector2 = ridge_span(wing, _style)
	var low: float = span.x
	var high: float = span.y
	if high - low < 0.3:
		return
	var side: Vector3 = Vector3(wing.across().x, 0.0, wing.across().y)
	var middle: Vector2 = wing.point((low + high) * 0.5, 0.0)
	_box(
		_place(middle, _style.eaves + wing.rise + BuildingModel.ROOF_LIFT - 0.01),
		Basis(side * 0.13, Vector3.UP * 0.06, side.cross(Vector3.UP) * (high - low) * 0.5),
		_style.roof_layer, _style.roof_color * 0.9
	)


## Zwischen geneigten Dächern liegt statt Kies ein Zinkblech ([param is_metal]).
func _add_flat(
	area: PackedVector2Array, height: float, upward: bool, is_metal: bool = false
) -> void:
	const ZINC: Color = Color(0.3, 0.31, 0.33)
	var first: int = solids.vertices.size()
	var color: Color = _style.roof_color if upward else _style.trim_color
	for point: Vector2 in area:
		solids.add_vertex(
			_place(point, height), Vector3.UP if upward else Vector3.DOWN, point, ZINC if is_metal else color
		)
	var is_sheet: bool = is_metal or not upward
	_finish(BuildingStyle.Layer.SHEET_METAL if is_sheet else BuildingStyle.Layer.FLAT_ROOF)
	var triangles: PackedInt32Array = Polygons.triangulate(area)
	for index: int in range(0, triangles.size(), 3):
		var a: int = triangles[index]
		var b: int = triangles[index + 1]
		var c: int = triangles[index + 2]
		var clockwise: bool = (area[b] - area[a]).cross(area[c] - area[a]) > 0.0
		if clockwise == upward:
			solids.add_triangle(first + a, first + b, first + c)
		else:
			solids.add_triangle(first + a, first + c, first + b)


## Attika: Innenseite und Blechabdeckung.
func _add_parapet() -> void:
	var ring: PackedVector2Array = _model.plan.ring
	var inner: PackedVector2Array = []
	var count: int = ring.size()
	for index: int in count:
		var before: Vector2 = (ring[index] - ring[index - 1]).normalized()
		var after: Vector2 = (ring[(index + 1) % count] - ring[index]).normalized()
		var bisector: Vector2 = Vector2(before.y + after.y, -before.x - after.x).normalized()
		var share: float = maxf(bisector.dot(Vector2(before.y, -before.x)), 0.4)
		inner.append(ring[index] + bisector * _PARAPET_WIDTH / share)
	var low: float = _style.eaves
	var high: float = low + _PARAPET_HEIGHT
	for index: int in count:
		var next: int = (index + 1) % count
		var length: float = ring[index].distance_to(ring[next])
		_quad(
			_place(inner[next], high), _place(inner[index], high),
			_place(inner[index], low), _place(inner[next], low),
			Rect2(0.0, high, length, -_PARAPET_HEIGHT), _style.wall_layer, _style.wall_color
		)
		_quad(
			_place(inner[index], high), _place(inner[next], high),
			_place(ring[next], high), _place(ring[index], high),
			Rect2(0.0, 0.0, length, _PARAPET_WIDTH),
			BuildingStyle.Layer.CONCRETE, Color(0.5, 0.5, 0.51)
		)


func _add_panel(panel: BuildingModel.WallPanel) -> void:
	const OFFSET: float = 0.012
	var color: Color = Color(_style.wall_color, _style.frame / 7.0)
	var first: int = openings.vertices.size()
	var normal: Vector3 = panel.right.cross(panel.up)
	for corner: Vector2 in [
		Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0)
	] as Array[Vector2]:
		var local: Vector2 = corner * panel.size
		openings.add_vertex(panel.at(local.x, local.y, OFFSET) - _origin, normal, local, color)
		openings.add_custom(Vector4(
			panel.size.x, panel.size.y, panel.kind + 16 * panel.traits, panel.seed_value
		))
	openings.add_triangle(first, first + 1, first + 2)
	openings.add_triangle(first, first + 2, first + 3)
	if panel.balcony:
		_add_balcony(panel)


func _add_balcony(panel: BuildingModel.WallPanel) -> void:
	var right: Vector3 = panel.right
	var out: Vector3 = right.cross(Vector3.UP)
	var half: float = panel.size.x * 0.5 + 0.55
	var middle: Vector3 = panel.at(panel.size.x * 0.5, 0.0) - _origin
	var depth: float = 0.75
	_box(
		middle + out * depth + Vector3.DOWN * 0.12,
		Basis(right * half, Vector3.UP * 0.09, out * depth),
		BuildingStyle.Layer.CONCRETE, Color(0.85, 0.85, 0.83)
	)
	if _style.railing != BuildingStyle.Railing.SOLID:
		return
	var parapet: Color = _style.wall_color * 0.94
	_box(
		middle + out * (depth * 2.0 - 0.05) + Vector3.UP * 0.45,
		Basis(right * half, Vector3.UP * 0.5, out * 0.05), BuildingStyle.Layer.PLASTER, parapet
	)
	for side: float in [-1.0, 1.0] as Array[float]:
		_box(
			middle + out * depth + right * side * (half - 0.05) + Vector3.UP * 0.45,
			Basis(right * 0.05, Vector3.UP * 0.5, out * depth), BuildingStyle.Layer.PLASTER, parapet
		)


func _add_chimney(top: Vector3) -> void:
	var axis: Vector2 = _model.plan.wings[0].axis
	var right: Vector3 = Vector3(axis.x, 0.0, axis.y)
	var out: Vector3 = right.cross(Vector3.UP)
	var half: float = 1.3
	var center: Vector3 = _place(Vector2(top.x, top.z), _style.eaves + top.y - half)
	# In Schiefergegenden sind auch die Schornsteinköpfe verschiefert.
	var layer: BuildingStyle.Layer = BuildingStyle.Layer.PLASTER
	var color: Color = _style.wall_color
	if _seed < 0.35 or _style.roof_layer == BuildingStyle.Layer.SLATE:
		layer = BuildingStyle.Layer.SLATE
		color = BuildingStyle.SLATE
	elif _seed < 0.75:
		layer = BuildingStyle.Layer.BRICK
		color = Color(0.86, 0.84, 0.82)
	_box(center, Basis(right * 0.3, Vector3.UP * half, out * 0.24), layer, color)
	_box(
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
	_quad(
		_place(left_front, high), _place(right_front, high),
		_place(right_front, low), _place(left_front, low),
		Rect2(0.0, dormer.height, dormer.width, -dormer.height), _style.wall_layer, _style.wall_color
	)
	# Wangen als Dreiecke zwischen Front und Dachfläche.
	_quad(
		_place(left_front + back, peak), _place(left_front, high),
		_place(left_front, low), _place(left_front + back, peak),
		Rect2(0.0, 0.0, 1.0, 1.0), _style.roof_layer, _style.roof_color
	)
	_quad(
		_place(right_front, high), _place(right_front + back, peak),
		_place(right_front, low), _place(right_front, low),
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
	_add_roof_piece(piece)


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
		_quad(
			_place(left_corner, tower.top), _place(right_corner, tower.top),
			_place(right_corner, bottom), _place(left_corner, bottom),
			Rect2(step * half * 2.0, tower.top, half * 2.0, -height),
			_style.wall_layer, _style.wall_color, tower.top
		)
		var eave_left: Vector3 = _place(tower.center + (out - right) * (half + 0.22), tower.top - 0.05)
		var eave_right: Vector3 = _place(tower.center + (out + right) * (half + 0.22), tower.top - 0.05)
		var tip: Vector3 = _place(tower.center, tower.top + tower.spire)
		var normal: Vector3 = (eave_right - tip).cross(eave_left - tip).normalized()
		if normal.y < 0.0:
			normal = -normal
		var first: int = solids.add_vertex(tip, normal, Vector2(0.0, tower.spire), _style.roof_color)
		solids.add_vertex(eave_right, normal, Vector2(half, 0.0), _style.roof_color)
		solids.add_vertex(eave_left, normal, Vector2(-half, 0.0), _style.roof_color)
		solids.add_triangle(first, first + 1, first + 2)
		_finish(_style.roof_layer)
		# Unterseite des Dachüberstands.
		_quad(
			_place(right_corner, tower.top - 0.05), _place(left_corner, tower.top - 0.05),
			eave_left, eave_right, Rect2(0.0, 0.0, half * 2.0, 0.22),
			BuildingStyle.Layer.WOOD, Color(0.35, 0.33, 0.31)
		)


## Überdachung auf Stützen (Tankstelle, Carport, Unterstand).
func _add_canopy() -> void:
	const DEPTH: float = 0.35
	var ring: PackedVector2Array = _model.plan.ring
	var top: float = _style.eaves
	for wall: BuildingModel.Wall in _model.walls:
		_quad(
			_place(wall.from, top), _place(wall.to, top),
			_place(wall.to, top - DEPTH), _place(wall.from, top - DEPTH),
			Rect2(0.0, 0.0, wall.length, -DEPTH), BuildingStyle.Layer.CONCRETE, _style.wall_color
		)
		var posts: int = maxi(1, int(wall.length / 5.0))
		for post: int in posts:
			var at: Vector2 = wall.point(wall.length * post / posts + 0.35, -0.35)
			var low: float = _model.ground_at(at) - _model.floor_height - 0.3
			_box(
				_place(at, (top + low) * 0.5),
				Basis(Vector3.RIGHT * 0.07, Vector3.UP * (top - low) * 0.5, Vector3.BACK * 0.07),
				BuildingStyle.Layer.CONCRETE, Color(0.6, 0.61, 0.62)
			)
	_add_flat(ring, top, true)
	_add_flat(ring, top - DEPTH, false)
