class_name FenceMesher
extends RefCounted
## Baut Zäune, Mauern und Tore. Sie folgen dem Gelände Feld für Feld.

const _BAY: float = 2.2
const _FOOTING: float = 0.35
const _WOODS: Array[Color] = [
	Color(0.86, 0.85, 0.81), Color(0.56, 0.42, 0.28), Color(0.4, 0.28, 0.19), Color(0.52, 0.49, 0.45),
	Color(0.62, 0.45, 0.29), Color(0.88, 0.87, 0.84),
]
const _METALS: Array[Color] = [
	Color(0.13, 0.14, 0.15), Color(0.07, 0.07, 0.07), Color(0.1, 0.2, 0.13), Color(0.55, 0.57, 0.58),
]
const _COPING: Color = Color(0.82, 0.8, 0.76)

var _canvas: PlotCanvas
var _ground: GroundLevel
var _wall_layer: BuildingStyle.Layer
var _wall_color: Color


func _init(canvas: PlotCanvas, ground: GroundLevel) -> void:
	_canvas = canvas
	_ground = ground


## Mauern neben einem Haus greifen oft dessen Baustoff auf.
func match_house(style: BuildingStyle) -> void:
	_wall_layer = style.wall_layer
	_wall_color = style.wall_color


func add_border(border: Plot.Border) -> void:
	if border.kind == Plot.Fence.HEDGE:
		HedgeMesher.plant(_canvas, _ground, border)
		return
	var bays: int = maxi(1, roundi(border.from.distance_to(border.to) / _BAY))
	var feet: PackedVector3Array = []
	for post: int in bays + 1:
		feet.append(border.foot(border.from.lerp(border.to, post / float(bays)), _ground))
	if border.kind == Plot.Fence.MESH:
		_add_wire_fence(border, feet)
		return
	var run: float = 0.0
	for bay: int in bays:
		_add_bay(border.kind, feet[bay], feet[bay + 1], border.height, border.look, run)
		run += Vector2(feet[bay + 1].x - feet[bay].x, feet[bay + 1].z - feet[bay].z).length()
	for post: int in feet.size():
		var is_free_end: bool = (
			post == 0 and border.ends_from or post == feet.size() - 1 and border.ends_to
		)
		_add_post(border.kind, feet[post], feet[-1] - feet[0], border.height, border.look, is_free_end)


## Drahtgeflecht an runden Pfosten. Fällt das Gelände unter der Ebene des Zauns ab, reicht beides
## bis auf den Boden hinunter.
func _add_wire_fence(border: Plot.Border, feet: PackedVector3Array) -> void:
	const DEPTH: float = 0.2
	var color: Color = _wire_color(border.look)
	var right: Vector3 = _level(feet[-1] - feet[0])
	var drops: PackedFloat32Array = []
	var deepest: float = 0.0
	for foot: Vector3 in feet:
		drops.append(border.drop(Vector2(foot.x, foot.z), _ground))
		deepest = maxf(deepest, drops[-1])
		_place_post(
			PlotKit.ROUND_POST, foot, right, right.cross(Vector3.UP), DEPTH + drops[-1],
			border.height + 0.05, color
		)
	var run: float = 0.0
	for bay: int in feet.size() - 1:
		_add_wire(
			feet[bay], feet[bay + 1], Vector2(drops[bay], drops[bay + 1]), border.height, border.look, run
		)
		run += Vector2(feet[bay + 1].x - feet[bay].x, feet[bay + 1].z - feet[bay].z).length()
	_add_far_posts(feet, DEPTH + deepest, border.height, border.look)


static func _level(along: Vector3) -> Vector3:
	return Vector3(along.x, 0.0, along.z).normalized()


static func _across(a: Vector3, b: Vector3) -> Vector3:
	return Vector3(b.z - a.z, 0.0, a.x - b.x).normalized()


func _add_bay(
	kind: Plot.Fence, a: Vector3, b: Vector3, height: float, look: int, run: float
) -> void:
	match kind:
		Plot.Fence.PICKETS:
			_add_pickets(a, b, 0.06, height, look)
		Plot.Fence.BARS:
			_add_bars(a, b, 0.08, height, look)
		Plot.Fence.SCREEN:
			_place_panel(
				PlotKit.SCREEN + (look >> 5) % 2, a, b, 0.04, height, _wood(look % 4 + 1)
			)
		Plot.Fence.WALL:
			_add_wall(a, b, height, 0.12, look, run)
		Plot.Fence.LOW_WALL:
			_add_wall(a, b, height, 0.12, look, run)
			match look % 4:
				0:
					_add_pickets(a, b, height + 0.1, height + 0.62, look >> 2)
				1:
					_add_bars(a, b, height + 0.1, height + 0.6, look >> 2)


func _add_post(
	kind: Plot.Fence, foot: Vector3, along: Vector3, height: float, look: int, is_free_end: bool
) -> void:
	var right: Vector3 = _level(along)
	var side: Vector3 = right.cross(Vector3.UP)
	match kind:
		Plot.Fence.PICKETS, Plot.Fence.SCREEN:
			var top: float = height + (0.06 if kind == Plot.Fence.PICKETS else 0.05)
			_place_post(PlotKit.TIMBER_POST, foot, right, side, _FOOTING, top, _wood(look))
		Plot.Fence.BARS:
			_place_post(PlotKit.STEEL_POST, foot, right, side, 0.14, height + 0.04, _metal(look))
		Plot.Fence.WALL:
			if is_free_end:
				_add_pillar(foot, right, side, 0.19, height + 0.22, look)
		Plot.Fence.LOW_WALL:
			if is_free_end or look % 4 < 2:
				_add_pillar(foot, right, side, 0.16, height + (0.72 if look % 4 < 2 else 0.35), look)


## Pfosten von Drahtzäunen aus der Ferne: je Stück bis zu [constant FencePanels.ROW] auf einmal.
func _add_far_posts(feet: PackedVector3Array, depth: float, height: float, look: int) -> void:
	var side: Vector3 = _across(feet[-1], feet[0])
	for first: int in range(0, feet.size(), FencePanels.ROW):
		var last: int = mini(first + FencePanels.ROW, feet.size()) - 1
		var spacing: Vector3 = (feet[last] - feet[first]) / maxi(last - first, 1)
		if last == first:
			spacing = side.cross(Vector3.UP)
		_canvas.place(PlotKit.FAR_POSTS + last - first, Transform3D(
			Basis(spacing / FencePanels.LENGTH, Vector3.UP * (height + 0.05 + depth), side),
			feet[first] + Vector3.DOWN * depth
		), _wire_color(look))


func _place_post(
	part: int, foot: Vector3, right: Vector3, side: Vector3, depth: float, top: float, color: Color
) -> void:
	_canvas.place(part, Transform3D(
		Basis(right, Vector3.UP * (top + depth), side), foot + Vector3.DOWN * depth
	), color)


static func _wood(look: int) -> Color:
	return _WOODS[look % _WOODS.size()]


static func _metal(look: int) -> Color:
	return _METALS[look % _METALS.size()]


static func _wire_color(look: int) -> Color:
	return Color(0.12, 0.26, 0.16) if look % 5 < 3 else Color(0.5, 0.52, 0.53)


## Stellt ein vorgefertigtes Feld zwischen zwei Pfosten; es folgt der Neigung.
func _place_panel(
	part: int, a: Vector3, b: Vector3, low: float, high: float, color: Color
) -> void:
	_canvas.place(part, Transform3D(
		Basis((b - a) / FencePanels.LENGTH, Vector3.UP * (high - low) / FencePanels.HEIGHT, _across(b, a)),
		a + Vector3.UP * low
	), color)


func _add_pickets(a: Vector3, b: Vector3, low: float, high: float, look: int) -> void:
	_place_panel(
		PlotKit.PICKETS + (look >> 4) % FencePanels.PICKET_HEADS, a, b, low, high, _wood(look)
	)


func _add_bars(a: Vector3, b: Vector3, low: float, high: float, look: int) -> void:
	_place_panel(PlotKit.BARS + (1 if look % 3 == 0 else 0), a, b, low, high, _metal(look))


## [param drops]: so weit reicht das Geflecht an beiden Enden unter den Fußpunkt.
func _add_wire(
	a: Vector3, b: Vector3, drops: Vector2, height: float, look: int, run: float
) -> void:
	const GAP: float = 0.04
	var color: Color = _wire_color(look)
	color.a = 1.0 if (look >> 3) % 2 == 0 else 0.0
	var length: float = Vector2(b.x - a.x, b.z - a.z).length()
	var from: Vector3 = a - _canvas.origin
	var to: Vector3 = b - _canvas.origin
	var depth: float = height - GAP + (drops.x + drops.y) * 0.5
	_canvas.wire.add_quad(
		from + Vector3.UP * height, to + Vector3.UP * height, to + Vector3.UP * (GAP - drops.y),
		from + Vector3.UP * (GAP - drops.x), Rect2(run, height, length, -depth), color
	)


## Baustoff und Farbe einer Mauer.
func _masonry(look: int) -> Array:
	match (look >> 6) % 5:
		0, 1:
			return [_wall_layer, _wall_color]
		2, 3:
			return [BuildingStyle.Layer.STONE, Color(0.95, 0.95, 0.95)]
	return [BuildingStyle.Layer.CONCRETE, Color(0.9, 0.89, 0.86)]


func _add_wall(
	a: Vector3, b: Vector3, height: float, half: float, look: int, run: float
) -> void:
	var side: Vector3 = _across(a, b) * half
	var masonry: Array = _masonry(look)
	var color: Color = masonry[1]
	_canvas.wall_face(a + side, b + side, -_FOOTING, height, run, color)
	_canvas.wall_face(b - side, a - side, -_FOOTING, height, run, color)
	_canvas.finish(masonry[0] as BuildingStyle.Layer, 0.1, height + 0.4)
	var top: Vector3 = Vector3.UP * (height + 0.03)
	_canvas.beam(
		a + top, b + top, side / half, Vector2(half + 0.045, 0.03), _COPING, BuildingStyle.Layer.CONCRETE,
		0.2
	)


func _add_pillar(
	foot: Vector3, right: Vector3, side: Vector3, half: float, height: float, look: int
) -> void:
	var masonry: Array = _masonry(look)
	_canvas.block(
		foot + Vector3.UP * (height - _FOOTING) * 0.5,
		Basis(right * half, Vector3.UP * (height + _FOOTING) * 0.5, side * half),
		masonry[1] as Color, masonry[0] as BuildingStyle.Layer, 0.35
	)
	_canvas.block(
		foot + Vector3.UP * (height + 0.035),
		Basis(right * (half + 0.05), Vector3.UP * 0.035, side * (half + 0.05)), _COPING,
		BuildingStyle.Layer.CONCRETE, 0.6
	)


func add_gate(gate: Plot.Gate) -> void:
	var a: Vector3 = _ground.at(gate.from)
	var b: Vector3 = _ground.at(gate.to)
	var middle: Vector3 = (a + b) * 0.5
	# Torflügel hängen waagerecht über dem höchsten Punkt.
	var level: float = maxf(maxf(a.y, b.y), _ground.height_at((gate.from + gate.to) * 0.5)) + 0.04
	var side: Vector3 = _across(a, b)
	var is_wide: bool = gate.from.distance_to(gate.to) > 2.0
	var ends: PackedVector3Array = [Vector3(a.x, level, a.z), Vector3(b.x, level, b.z)]
	if is_wide:
		ends.insert(1, Vector3(middle.x, level, middle.z))
	for leaf: int in ends.size() - 1:
		var inset: Vector3 = (ends[leaf + 1] - ends[leaf]).normalized() * 0.03
		var from: Vector3 = ends[leaf] + inset
		var to: Vector3 = ends[leaf + 1] - inset
		match gate.kind:
			Plot.Fence.PICKETS:
				_add_pickets(from, to, 0.05, gate.height - 0.02, gate.look)
			Plot.Fence.WALL:
				_add_yard_leaf(from, to, side, gate.height + 0.1, gate.look)
			_:
				_add_bars(from, to, 0.05, gate.height - 0.02, gate.look)


## Hoftorflügel aus stehenden Brettern im Rahmen.
func _add_yard_leaf(from: Vector3, to: Vector3, side: Vector3, height: float, look: int) -> void:
	const COLORS: Array[Color] = [
		Color(0.36, 0.25, 0.17), Color(0.2, 0.28, 0.2), Color(0.45, 0.44, 0.42), Color(0.5, 0.36, 0.23)
	]
	var color: Color = COLORS[look % COLORS.size()]
	for face: float in [1.0, -1.0] as Array[float]:
		var offset: Vector3 = side * 0.025 * face
		if face > 0.0:
			_canvas.wall_face(from + offset, to + offset, 0.05, height, 0.0, color)
		else:
			_canvas.wall_face(to + offset, from + offset, 0.05, height, 0.0, color)
	_canvas.finish(BuildingStyle.Layer.WOOD, 0.0)
	for share: float in [0.12, 0.85] as Array[float]:
		var lift: Vector3 = Vector3.UP * height * share
		_canvas.beam(
			from + lift, to + lift, side, Vector2(0.045, 0.055), color * 0.9, BuildingStyle.Layer.WOOD,
			FencePanels.board(look)
		)
	_canvas.beam(
		from + Vector3.UP * height, to + Vector3.UP * height, side, Vector2(0.05, 0.03), color * 0.85,
		BuildingStyle.Layer.WOOD, FencePanels.board(look + 1)
	)
