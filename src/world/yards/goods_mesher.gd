class_name GoodsMesher
extends RefCounted
## Lagergut auf Betriebshöfen: Steinstapel, Container, Mulden, Paletten und Rundballen. Jedes
## Teil steht für [YardKit] einzeln im Ursprung, x zeigt längs.

const _TIMBER: Color = Color(0.56, 0.44, 0.3)
const _STEEL: Color = Color(0.4, 0.42, 0.43)
const _STONES: Array[Color] = [
	Color(0.6, 0.59, 0.56), Color(0.66, 0.65, 0.62), Color(0.55, 0.54, 0.52), Color(0.62, 0.6, 0.55)
]
const _PAVERS: Array[Color] = [
	Color(0.27, 0.27, 0.29), Color(0.5, 0.27, 0.21), Color(0.58, 0.51, 0.4), Color(0.45, 0.44, 0.43)
]
const _CONTAINERS: Array[Color] = [
	Color(0.12, 0.25, 0.42), Color(0.46, 0.15, 0.1), Color(0.42, 0.44, 0.45), Color(0.13, 0.31, 0.22)
]
const _SKIPS: Array[Color] = [
	Color(0.7, 0.5, 0.06), Color(0.1, 0.24, 0.45), Color(0.14, 0.32, 0.18), Color(0.44, 0.43, 0.41)
]
const _FILMS: Array[Color] = [
	Color(0.68, 0.74, 0.66), Color(0.8, 0.8, 0.77), Color(0.68, 0.74, 0.66), Color(0.68, 0.56, 0.32)
]

var _canvas: PlotCanvas
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


## [param is_coarse]: schlichte Fassung für die Ferne.
static func build(goods: YardData.Goods, look: int, is_coarse: bool = false) -> PlotCanvas:
	var mesher: GoodsMesher = GoodsMesher.new()
	mesher._canvas = PlotCanvas.new(Vector3.ZERO, is_coarse)
	mesher._random.seed = hash(goods * 53 + look)
	match goods:
		YardData.Goods.BLOCKS:
			mesher._add_stacks(_STONES[look], 1 + look % 3, 0.98)
		YardData.Goods.PAVERS:
			mesher._add_stacks(_PAVERS[look], 1 + look % 2, 0.72)
		YardData.Goods.CONTAINER:
			mesher._add_container(_CONTAINERS[look])
		YardData.Goods.SKIP:
			mesher._add_skip(_SKIPS[look], look)
		YardData.Goods.BALES:
			mesher._add_bales(_FILMS[look])
		YardData.Goods.PALLETS:
			mesher._add_pallets()
	return mesher._canvas


func _box(center: Vector3, half: Vector3, color: Color, hidden: int = 0) -> void:
	_canvas.paint.add_box(center, Basis.from_scale(half), color, hidden)


func _wood(center: Vector3, half: Vector3, shade: float) -> void:
	_canvas.block(
		center, Basis.from_scale(half), _TIMBER * shade, BuildingStyle.Layer.WOOD, 0.012 / 7.0
	)


## Zwei Reihen zu acht Paletten, oben unregelmäßig abgeräumt.
func _add_stacks(color: Color, layers: int, height: float) -> void:
	const PITCH: Vector2 = Vector2(1.22, 1.14)
	const COLUMNS: int = 8
	if _canvas.is_coarse:
		# Je Lage liegen alle Paletten in einem Stück unter den Steinen.
		for layer: int in layers:
			_wood(
				Vector3(0.0, layer * (height + 0.13) + 0.065, 0.0),
				Vector3(PITCH.x * COLUMNS * 0.5 - 0.05, 0.065, PITCH.y - 0.07), 0.8
			)
	for column: int in COLUMNS:
		for row: int in 2:
			var count: int = layers - (1 if _random.randf() < 0.18 else 0)
			var center: Vector3 = Vector3(
				(column - (COLUMNS - 1) * 0.5) * PITCH.x, 0.0, (row - 0.5) * PITCH.y
			)
			center.x += _random.randf_range(-0.03, 0.03)
			center.z += _random.randf_range(-0.03, 0.03)
			for layer: int in count:
				var foot: float = layer * (height + 0.13)
				if not _canvas.is_coarse:
					for runner: float in [-0.42, 0.0, 0.42] as Array[float]:
						_wood(center + Vector3(0.0, foot + 0.06, runner), Vector3(0.56, 0.06, 0.05), 0.85)
				_add_courses(
					center + Vector3.UP * (foot + 0.13), Vector3(0.56, height, 0.5),
					color * _random.randf_range(0.93, 1.06)
				)


## Steinlagen auf einer Palette, ringsum waagerecht geschichtet. [param size]: halbe Länge, Höhe,
## halbe Breite.
func _add_courses(foot: Vector3, size: Vector3, color: Color) -> void:
	var ring: PackedVector3Array = []
	for corner: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)] as Array[Vector2]:
		ring.append(foot + Vector3(corner.x * size.x, 0.0, corner.y * size.z))
	for side: int in 4:
		_canvas.wall_face(ring[side], ring[(side + 1) % 4], 0.0, size.y, side * 0.5, color)
	var top: Vector3 = Vector3.UP * size.y
	_canvas.solid.add_quad(
		ring[3] + top, ring[2] + top, ring[1] + top, ring[0] + top,
		Rect2(0.0, 0.0, size.x * 2.0, size.z * 2.0), color
	)
	_canvas.finish(BuildingStyle.Layer.BLOCKS, 0.0)


## Zwanzig-Fuß-Container mit Trapezblech und Türen an einer Stirnseite.
func _add_container(color: Color) -> void:
	const HALF: Vector3 = Vector3(3.03, 1.3, 1.22)
	const POST: float = 0.075
	const DEPTH: float = 0.036
	var dark: Color = color * 0.78
	for x: float in [-1.0, 1.0] as Array[float]:
		for z: float in [-1.0, 1.0] as Array[float]:
			_box(Vector3(x * (HALF.x - POST), HALF.y, z * (HALF.z - POST)), Vector3(POST, HALF.y, POST), dark)
	for z: float in [-1.0, 1.0] as Array[float]:
		for y: float in [POST, HALF.y * 2.0 - 0.05] as Array[float]:
			_box(Vector3(0.0, y, z * (HALF.z - 0.05)), Vector3(HALF.x, 0.05 if y > 1.0 else POST, 0.05), dark)
		_add_corrugation(
			Vector3(-z * (HALF.x - POST * 2.0), 0.0, z * (HALF.z - 0.012)), Vector3(z, 0.0, 0.0),
			(HALF.x - POST * 2.0) * 2.0, POST * 2.0, HALF.y * 2.0 - 0.1, DEPTH, color
		)
	_add_corrugation(
		Vector3(-HALF.x + 0.012, 0.0, -HALF.z + POST * 2.0), Vector3(0.0, 0.0, 1.0),
		(HALF.z - POST * 2.0) * 2.0, POST * 2.0, HALF.y * 2.0 - 0.1, DEPTH, color
	)
	_box(Vector3(0.0, HALF.y * 2.0 - 0.04, 0.0), Vector3(HALF.x - 0.05, 0.02, HALF.z - 0.05), color * 1.05)
	for side: float in [-1.0, 1.0] as Array[float]:
		_box(
			Vector3(HALF.x - 0.04, HALF.y, side * (HALF.z * 0.5 - 0.02)),
			Vector3(0.03, HALF.y - 0.1, HALF.z * 0.5 - 0.05), color
		)
		for rod: float in [0.28, 0.72] as Array[float]:
			var z: float = side * HALF.z * rod
			_canvas.tube(Vector3(HALF.x + 0.02, 0.12, z), Vector3(HALF.x + 0.02, HALF.y * 2.0 - 0.1, z), 0.017, 6, _STEEL)
			_box(Vector3(HALF.x + 0.035, 1.05, z + 0.12), Vector3(0.012, 0.018, 0.13), _STEEL)


## Trapezblech von [param from] in Richtung [param along]; sichtbar von rechts der Laufrichtung.
func _add_corrugation(
	from: Vector3, along: Vector3, length: float, low: float, high: float, depth: float, color: Color
) -> void:
	const PERIOD: float = 0.27
	const SHAPE: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.26, 0.0), Vector2(0.5, 1.0), Vector2(0.76, 1.0)]
	if _canvas.is_coarse:
		var end: Vector3 = from + along * length
		_canvas.paint.add_quad(
			from + Vector3.UP * high, end + Vector3.UP * high, end + Vector3.UP * low, from + Vector3.UP * low,
			Rect2(0.0, 0.0, 1.0, 1.0), color * 1.03
		)
		return
	var inward: Vector3 = along.cross(Vector3.UP) * -depth
	var waves: int = maxi(1, roundi(length / PERIOD))
	var points: PackedVector3Array = []
	for wave: int in waves:
		for corner: Vector2 in SHAPE:
			points.append(from + along * (wave + corner.x) * length / waves + inward * corner.y)
	points.append(from + along * length)
	for index: int in points.size() - 1:
		var a: Vector3 = points[index]
		var b: Vector3 = points[index + 1]
		_canvas.paint.add_quad(
			a + Vector3.UP * high, b + Vector3.UP * high, b + Vector3.UP * low, a + Vector3.UP * low,
			Rect2(0.0, 0.0, 1.0, 1.0), color
		)


## Absetzmulde: unten schmaler, mit Rand, Rippen und Inhalt.
func _add_skip(color: Color, look: int) -> void:
	const LOW: Vector2 = Vector2(1.02, 0.78)
	const HIGH: Vector2 = Vector2(1.76, 0.9)
	const TOP: float = 1.32
	var ring: Array[Vector2] = [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]
	for side: int in 4:
		var a: Vector2 = ring[side]
		var b: Vector2 = ring[(side + 1) % 4]
		var outer: PackedVector3Array = [
			Vector3(a.x * HIGH.x, TOP, a.y * HIGH.y), Vector3(b.x * HIGH.x, TOP, b.y * HIGH.y),
			Vector3(b.x * LOW.x, 0.08, b.y * LOW.y), Vector3(a.x * LOW.x, 0.08, a.y * LOW.y)
		]
		_canvas.paint.add_quad(outer[0], outer[1], outer[2], outer[3], Rect2(0, 0, 1, 1), color)
		var inset: Vector3 = Vector3(0.0, -0.02, 0.0)
		_canvas.paint.add_quad(
			outer[1] * 0.985 + inset, outer[0] * 0.985 + inset, outer[3] * 0.97 + inset, outer[2] * 0.97 + inset,
			Rect2(0, 0, 1, 1), color * 0.55
		)
		_canvas.tube(outer[0], outer[1], 0.035, 6, color * 0.9)
	for x: float in [-0.75, 0.0, 0.75] as Array[float]:
		for z: float in [-1.0, 1.0] as Array[float]:
			var foot: Vector3 = Vector3(x, 0.1, z * (LOW.y + 0.02))
			var head: Vector3 = Vector3(x, TOP - 0.04, z * (HIGH.y + 0.02))
			_canvas.paint.add_box(
				(foot + head) * 0.5, Basis(Vector3(0.035, 0.0, 0.0), (head - foot) * 0.5, Vector3(0.0, 0.0, 0.03)),
				color * 0.92
			)
	for x: float in [-0.55, 0.55] as Array[float]:
		for z: float in [-1.0, 1.0] as Array[float]:
			_canvas.tube(Vector3(x, 0.95, z * 0.88), Vector3(x, 0.95, z * 1.0), 0.05, 8, _STEEL)
	if look % 3 != 2:
		_add_heap(Vector2(HIGH.x * 0.93, HIGH.y * 0.9), TOP - 0.3, Color(0.44, 0.41, 0.37) if look % 2 == 0 else Color(0.36, 0.27, 0.19))


## Schüttgut als flacher, unregelmäßiger Haufen.
func _add_heap(half: Vector2, level: float, color: Color) -> void:
	var cells: Vector2i = Vector2i(4, 2) if _canvas.is_coarse else Vector2i(8, 4)
	var points: PackedVector3Array = []
	for row: int in cells.y + 1:
		for column: int in cells.x + 1:
			var at: Vector2 = Vector2(column / float(cells.x), row / float(cells.y)) * 2.0 - Vector2.ONE
			var rise: float = maxf(1.0 - at.length_squared() * 0.6, 0.0) * 0.36
			points.append(Vector3(at.x * half.x, level + rise + _random.randf_range(-0.05, 0.05), at.y * half.y))
	for row: int in cells.y:
		for column: int in cells.x:
			var corner: int = row * (cells.x + 1) + column
			_canvas.paint.add_quad(
				points[corner], points[corner + 1], points[corner + cells.x + 2], points[corner + cells.x + 1],
				Rect2(0, 0, 1, 1), color * _random.randf_range(0.8, 1.12)
			)


## Pyramide aus sechs Rundballen, zwei hintereinander.
func _add_bales(color: Color) -> void:
	const RADIUS: float = 0.66
	const DEPTH: float = 1.24
	for level: int in 3:
		for number: int in 3 - level:
			for row: int in 2:
				var center: Vector3 = Vector3(
					(number - (2 - level) * 0.5) * RADIUS * 2.05, RADIUS * (0.97 + level * 1.72),
					(row - 0.5) * (DEPTH + 0.05) - DEPTH * 0.5
				)
				var shade: float = _random.randf_range(0.92, 1.05)
				# Aus der Ferne stoßen beide Reihen ohne Spalt aneinander.
				var length: float = DEPTH + (0.05 if _canvas.is_coarse and row == 0 else 0.0)
				_canvas.tube(center, center + Vector3(0.0, 0.0, length), RADIUS, 14, color * shade)
				for face: float in [0.0, 1.0] as Array[float]:
					if _canvas.is_coarse and int(face) != row:
						# Die Stirnseiten zwischen beiden Reihen sieht niemand.
						continue
					_add_disc(center + Vector3(0.0, 0.0, DEPTH * face), RADIUS, 1.0 if face > 0.5 else -1.0, color * shade * 0.94)


func _add_disc(center: Vector3, radius: float, side: float, color: Color) -> void:
	var shape: PackedVector2Array = []
	var corners: int = _canvas.paint.round_sides(radius, 14)
	for corner: int in corners:
		shape.append(Vector2.from_angle(corner * TAU / corners) * radius)
	_canvas.paint.add_polygon(
		shape, Transform3D(Basis(Vector3(side, 0.0, 0.0), Vector3.UP, Vector3(0.0, 0.0, side)), center), color
	)


## Zwei Stapel leerer Europaletten.
func _add_pallets() -> void:
	const PITCH: float = 0.146
	var counts: PackedInt32Array = [_random.randi_range(6, 13), _random.randi_range(6, 13)]
	for stack: int in counts.size():
		if _canvas.is_coarse:
			var half: float = counts[stack] * PITCH * 0.5
			_wood(Vector3((stack - 0.5) * 1.34, half, 0.0), Vector3(0.6, half, 0.4), 0.86)
			continue
		for number: int in counts[stack]:
			var center: Vector3 = Vector3(
				(stack - 0.5) * 1.34 + _random.randf_range(-0.03, 0.03), number * PITCH, _random.randf_range(-0.03, 0.03)
			)
			var shade: float = _random.randf_range(0.8, 1.1)
			for board: int in 5:
				_wood(center + Vector3(0.0, 0.133, (board - 2) * 0.166), Vector3(0.6, 0.011, 0.062), shade)
			for runner: float in [-0.35, 0.0, 0.35] as Array[float]:
				_wood(center + Vector3(0.0, 0.066, runner), Vector3(0.6, 0.055, 0.05), shade * 0.8)
