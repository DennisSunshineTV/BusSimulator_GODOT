class_name BuildingRoofMesher
extends RefCounted
## Baut Giebel, Dachflächen, Firste und die Attika eines Gebäudes.

const PARAPET_HEIGHT: float = 0.35
const _PARAPET_WIDTH: float = 0.24
const _ROOF_THICKNESS: float = 0.18

var _canvas: BuildingCanvas
var _model: BuildingModel
var _style: BuildingStyle


func _init(canvas: BuildingCanvas, model: BuildingModel) -> void:
	_canvas = canvas
	_model = model
	_style = model.style


func _add_gables() -> void:
	for gable: PackedVector3Array in _model.plan.gables:
		var along: float = 0.0
		for step: int in gable.size() - 1:
			var a: Vector2 = Vector2(gable[step].x, gable[step].z)
			var b: Vector2 = Vector2(gable[step + 1].x, gable[step + 1].z)
			var width: float = a.distance_to(b)
			var direction: Vector2 = (b - a) / maxf(width, 0.001)
			var normal: Vector3 = Vector3(-direction.y, 0.0, direction.x)
			var first: int = _canvas.solids.vertices.size()
			var low: float = _style.eaves
			for corner: Vector3 in [
				Vector3(a.x, low, a.y), Vector3(a.x, low + gable[step].y, a.y),
				Vector3(b.x, low + gable[step + 1].y, b.y), Vector3(b.x, low, b.y)
			] as Array[Vector3]:
				var flat: Vector2 = Vector2(corner.x, corner.z)
				_canvas.solids.add_vertex(
					_canvas.place(flat, corner.y), normal,
					Vector2(along + a.distance_to(flat), corner.y), _style.gable_color
				)
			_canvas.solids.add_triangle(first, first + 1, first + 2)
			_canvas.solids.add_triangle(first, first + 2, first + 3)
			along += width
	_canvas.finish(_style.gable_layer)


func add() -> void:
	_add_gables()
	for piece: RoofPiece in _model.plan.pieces:
		add_piece(piece)
	for wing: RoofWing in _model.plan.wings:
		_add_ridge(wing)
	var is_flat: bool = _style.shape == WorldTypes.RoofShape.FLAT
	for area: PackedVector2Array in _model.plan.flat_areas:
		add_flat(area, _style.eaves + (0.0 if is_flat else 0.06), true, not is_flat)
	if is_flat:
		_add_parapet()


func add_piece(piece: RoofPiece) -> void:
	var triangles: PackedInt32Array = Polygons.triangulate(piece.polygon)
	var count: int = piece.polygon.size()
	var normal: Vector3 = Vector3(-piece.gradient.x, 1.0, -piece.gradient.y).normalized()
	var right: Vector2 = Vector2(piece.gradient.y, -piece.gradient.x).normalized()
	var stretch: float = sqrt(1.0 + piece.gradient.length_squared())
	var uphill: Vector2 = piece.gradient.normalized()
	var top: int = _canvas.solids.vertices.size()
	for face: int in 2:
		for point: Vector2 in piece.polygon:
			var height: float = (
				_style.eaves + piece.height_at(point) + BuildingModel.ROOF_LIFT
				- (_ROOF_THICKNESS if face == 1 else 0.0)
			)
			_canvas.solids.add_vertex(
				_canvas.place(point, height), normal if face == 0 else -normal,
				Vector2(point.dot(right), point.dot(uphill) * stretch),
				_style.roof_color if face == 0 else _style.trim_color
			)
		_canvas.finish(_style.roof_layer if face == 0 else BuildingStyle.Layer.WOOD)
	for index: int in range(0, triangles.size(), 3):
		var a: int = triangles[index]
		var b: int = triangles[index + 1]
		var c: int = triangles[index + 2]
		var edge: Vector2 = piece.polygon[b] - piece.polygon[a]
		if edge.cross(piece.polygon[c] - piece.polygon[a]) < 0.0:
			var swap: int = b
			b = c
			c = swap
		_canvas.solids.add_triangle(top + a, top + b, top + c)
		_canvas.solids.add_triangle(top + count + a, top + count + c, top + count + b)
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
		var a: Vector3 = _canvas.solids.vertices[top + from]
		var b: Vector3 = _canvas.solids.vertices[top + to]
		_canvas.quad(
			a, b, _canvas.solids.vertices[top + count + to], _canvas.solids.vertices[top + count + from],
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
	_canvas.box(
		_canvas.place(middle, _style.eaves + wing.rise + BuildingModel.ROOF_LIFT - 0.01),
		Basis(side * 0.13, Vector3.UP * 0.06, side.cross(Vector3.UP) * (high - low) * 0.5),
		_style.roof_layer, _style.roof_color * 0.9
	)


## Zwischen geneigten Dächern liegt statt Kies ein Zinkblech ([param is_metal]).
func add_flat(
	area: PackedVector2Array, height: float, upward: bool, is_metal: bool = false
) -> void:
	const ZINC: Color = Color(0.3, 0.31, 0.33)
	var first: int = _canvas.solids.vertices.size()
	var color: Color = _style.roof_color if upward else _style.trim_color
	for point: Vector2 in area:
		_canvas.solids.add_vertex(
			_canvas.place(point, height), Vector3.UP if upward else Vector3.DOWN, point, ZINC if is_metal else color
		)
	var is_sheet: bool = is_metal or not upward
	_canvas.finish(BuildingStyle.Layer.SHEET_METAL if is_sheet else BuildingStyle.Layer.FLAT_ROOF)
	var triangles: PackedInt32Array = Polygons.triangulate(area)
	for index: int in range(0, triangles.size(), 3):
		var a: int = triangles[index]
		var b: int = triangles[index + 1]
		var c: int = triangles[index + 2]
		var clockwise: bool = (area[b] - area[a]).cross(area[c] - area[a]) > 0.0
		if clockwise == upward:
			_canvas.solids.add_triangle(first + a, first + b, first + c)
		else:
			_canvas.solids.add_triangle(first + a, first + c, first + b)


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
	var high: float = low + PARAPET_HEIGHT
	for index: int in count:
		var next: int = (index + 1) % count
		var length: float = ring[index].distance_to(ring[next])
		_canvas.quad(
			_canvas.place(inner[next], high), _canvas.place(inner[index], high),
			_canvas.place(inner[index], low), _canvas.place(inner[next], low),
			Rect2(0.0, high, length, -PARAPET_HEIGHT), _style.wall_layer, _style.wall_color
		)
		_canvas.quad(
			_canvas.place(inner[index], high), _canvas.place(inner[next], high),
			_canvas.place(ring[next], high), _canvas.place(ring[index], high),
			Rect2(0.0, 0.0, length, _PARAPET_WIDTH),
			BuildingStyle.Layer.CONCRETE, Color(0.5, 0.5, 0.51)
		)
