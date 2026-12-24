class_name TimberFrame
extends RefCounted
## Sichtfachwerk auf den Putzflächen: Schwellen, Ständer neben den Fenstern, Riegel und Streben.
## Das Erdgeschoss mehrstöckiger Häuser bleibt massiv.

const _HALF: float = 0.085
const _DEPTH: float = 0.014
const _WIDEST_FIELD: float = 1.35
const _TONES: Array[Color] = [
	Color(0.27, 0.19, 0.14), Color(0.33, 0.22, 0.15), Color(0.37, 0.18, 0.13), Color(0.22, 0.17, 0.14),
]

var _canvas: PartCanvas
var _model: BuildingModel
var _wall: BuildingModel.Wall
var _color: Color
var _number: int = 0


static func add(canvas: PartCanvas, model: BuildingModel) -> void:
	var frame: TimberFrame = TimberFrame.new()
	frame._canvas = canvas
	frame._model = model
	frame._color = _TONES[model.building.variation & 3]
	var style: BuildingStyle = model.style
	for wall: BuildingModel.Wall in model.walls:
		if wall.length < 1.5:
			continue
		frame._wall = wall
		for level: int in range(1 if style.levels > 1 else 0, style.levels):
			var top: float = style.eaves if level == style.levels - 1 else (level + 1) * style.level_height
			frame._add_storey(level * style.level_height, top)
	if style.gable_layer == BuildingStyle.Layer.PLASTER:
		for gable: PackedVector3Array in model.plan.gables:
			if gable.size() == 3 and gable[1].y > 1.5:
				frame._add_gable(gable)


## Balken zwischen zwei Punkten der Wandebene (x entlang der Wand, y über dem Erdgeschoss).
func _add_beam(from: Vector2, to: Vector2) -> void:
	var run: Vector2 = to - from
	var length: float = run.length()
	if length < 0.2:
		return
	run /= length
	var right: Vector3 = Vector3(_wall.direction.x, 0.0, _wall.direction.y)
	var out: Vector3 = Vector3(_wall.normal.x, 0.0, _wall.normal.y)
	var middle: Vector2 = (from + to) * 0.5
	var place: Vector2 = _wall.point(middle.x, _DEPTH * 0.5)
	_number += 1
	_canvas.block(
		Vector3(place.x, _model.floor_height + middle.y, place.y),
		Basis(
			(right * run.y - Vector3.UP * run.x) * _HALF,
			(right * run.x + Vector3.UP * run.y) * length * 0.5, out * _DEPTH
		),
		_color * (0.9 + 0.05 * (_number % 5)), BuildingStyle.Layer.WOOD, FencePanels.board(_number),
		SurfaceBuilder.BACK
	)


## Fensteröffnungen dieser Wand als (links, rechts, unten, oben).
func _openings_between(low: float, high: float) -> Array[Vector4]:
	var result: Array[Vector4] = []
	for panel: BuildingModel.WallPanel in _model.panels:
		if panel.wall == null or panel.wall.normal.dot(_wall.normal) < 0.99:
			continue
		var corner: Vector2 = Vector2(panel.origin.x, panel.origin.z)
		if absf((corner - _wall.from).dot(_wall.normal)) > 0.05:
			continue
		var left: float = (corner - _wall.from).dot(_wall.direction)
		var bottom: float = panel.origin.y - _model.floor_height
		if (
			left > -0.1 and left < _wall.length and bottom < high - 0.2 and bottom + panel.size.y > low + 0.2
		):
			result.append(Vector4(left, left + panel.size.x, bottom, bottom + panel.size.y))
	return result


func _add_storey(low: float, high: float) -> void:
	var openings: Array[Vector4] = _openings_between(low, high)
	var posts: PackedFloat32Array = [_HALF, _wall.length - _HALF]
	for opening: Vector4 in openings:
		posts.append(opening.x - _HALF)
		posts.append(opening.y + _HALF)
	posts = _with_fillers(posts)
	var last: int = posts.size() - 1
	for index: int in posts.size():
		if not _model.is_blocked(_wall, posts[index], low + 0.5):
			_add_beam(Vector2(posts[index], low + _HALF), Vector2(posts[index], high - _HALF))
	for index: int in last:
		var from: float = posts[index]
		var to: float = posts[index + 1]
		if _model.is_blocked(_wall, (from + to) * 0.5, low + 0.5):
			continue
		_add_beam(Vector2(from, low + _HALF), Vector2(to, low + _HALF))
		_add_beam(Vector2(from, high - _HALF), Vector2(to, high - _HALF))
		var window: Vector4 = _opening_at(openings, (from + to) * 0.5)
		if window != Vector4.ZERO:
			_add_beam(Vector2(from, window.w + _HALF), Vector2(to, window.w + _HALF))
			if window.z > low + 0.3:
				_add_beam(Vector2(from, window.z - _HALF), Vector2(to, window.z - _HALF))
			continue
		if index == 0:
			_add_beam(Vector2(to, low + 0.17), Vector2(from, high - 0.17))
		elif index == last - 1:
			_add_beam(Vector2(from, low + 0.17), Vector2(to, high - 0.17))
		else:
			_add_beam(Vector2(from, lerpf(low, high, 0.52)), Vector2(to, lerpf(low, high, 0.52)))


static func _opening_at(openings: Array[Vector4], x: float) -> Vector4:
	for opening: Vector4 in openings:
		if x > opening.x and x < opening.y:
			return opening
	return Vector4.ZERO


## Sortiert, streicht fast doppelte Ständer und teilt breite Felder.
static func _with_fillers(posts: PackedFloat32Array) -> PackedFloat32Array:
	posts.sort()
	var result: PackedFloat32Array = []
	for post: float in posts:
		if not result.is_empty():
			var gap: float = post - result[-1]
			if gap < 0.26:
				continue
			var fields: int = ceili(gap / _WIDEST_FIELD)
			var start: float = result[-1]
			for field: int in range(1, fields):
				result.append(start + gap * field / fields)
		result.append(post)
	return result


func _add_gable(gable: PackedVector3Array) -> void:
	_wall = BuildingModel.Wall.between(
		Vector2(gable[0].x, gable[0].z), Vector2(gable[2].x, gable[2].z)
	)
	if Geometry2D.is_point_in_polygon(_wall.point(_wall.length * 0.5, 0.3), _model.plan.ring):
		return
	var eaves: float = _model.style.eaves
	var rise: float = gable[1].y
	var half: float = _wall.length * 0.5
	var openings: Array[Vector4] = _openings_between(eaves, eaves + rise)
	var posts: PackedFloat32Array = [_HALF, _wall.length - _HALF]
	for opening: Vector4 in openings:
		posts.append(opening.x - _HALF)
		posts.append(opening.y + _HALF)
	for post: float in _with_fillers(posts):
		var top: float = rise * (1.0 - absf(post - half) / half) - 0.3
		if top > 0.4:
			_add_beam(Vector2(post, eaves + _HALF), Vector2(post, eaves + top))
	var level: float = _HALF
	while level < rise - 0.9:
		var reach: float = half * (1.0 - level / rise) - 0.35
		for side: float in [-1.0, 1.0] as Array[float]:
			var inner: float = half
			for opening: Vector4 in openings:
				if eaves + level > opening.z and eaves + level < opening.w:
					inner = opening.x if side < 0.0 else opening.y
			_add_beam(Vector2(half + side * reach, eaves + level), Vector2(inner, eaves + level))
		level += 1.25
