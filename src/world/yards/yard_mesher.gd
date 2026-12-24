class_name YardMesher
extends RefCounted
## Baut befestigte Höfe einer Kachel: Decke, Stellplätze, Einfassung, Baumscheiben und die
## Böschung zum Gelände.

## Stellplätze sind eine eigene Markierungsart in road.gdshader.
const _BAY_STYLE: float = 4.0
const _NO_YIELD: float = 1000.0
const _MARKING_LIFT: float = 0.006
const _KERB_WIDTH: float = 0.12
const _VERGE_WIDTH: float = 1.3
const _STEP: float = 2.0
const _LOOSE: Array[WorldTypes.Surface] = [
	WorldTypes.Surface.GRAVEL, WorldTypes.Surface.DIRT, WorldTypes.Surface.CLAY, WorldTypes.Surface.SAND
]
## Höfe, auf denen Autos parken, haben einen hohen Bordstein.
const _KERBED: Array[WorldTypes.YardKind] = [
	WorldTypes.YardKind.PARKING, WorldTypes.YardKind.BUSINESS, WorldTypes.YardKind.LOGISTICS
]

var decks: Dictionary[WorldTypes.Surface, SurfaceBuilder] = {}
var stone: SurfaceBuilder = SurfaceBuilder.new()
var verge: SurfaceBuilder = SurfaceBuilder.new()
var soil: SurfaceBuilder = SurfaceBuilder.new()

var _world: WorldData
var _ground: GroundLevel
var _origin: Vector3
var _area: Rect2
## Alter (b) und Zufallsbasis (a) der Decke sowie die Richtung ihrer Ausbesserungen.
var _look: Color
var _axis: Vector2


func _init(world: WorldData, ground: GroundLevel, area: Rect2) -> void:
	_world = world
	_ground = ground
	_area = area
	_origin = Vector3(area.position.x, 0.0, area.position.y)


func add(yard: YardData) -> void:
	_choose_look(yard)
	_add_deck(yard)
	_add_joints(yard)
	add_verge(yard)
	if yard.surface not in _LOOSE:
		for row: BayRow in yard.rows:
			if _area.has_point(row.center_of(floori(row.count * 0.5))):
				_add_row(row, _surface(yard))
	for bed: PackedVector2Array in yard.beds:
		if _area.has_point(bed[0]):
			_add_bed(bed)


## Nur die Böschung eines Hofs in Weltkoordinaten.
static func verge_faces(
	world: WorldData, ground: GroundLevel, yard: YardData, area: Rect2
) -> PackedVector3Array:
	var mesher: YardMesher = YardMesher.new(world, ground, area)
	mesher.add_verge(yard)
	var result: PackedVector3Array = mesher.verge.faces()
	for index: int in result.size():
		result[index] += mesher._origin
	return result


func to_mesh(materials: WorldMaterials) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	for surface: WorldTypes.Surface in decks:
		decks[surface].append_to(mesh, materials.road(surface))
	stone.append_to(mesh, materials.concrete, true)
	verge.append_to(mesh, materials.terrain)
	soil.append_to(mesh, materials.plots.paving[Plot.Paving.BED], true)
	return mesh


## Griffige Flächen als Dreiecke für die Kollision.
func paved_faces() -> PackedVector3Array:
	var result: PackedVector3Array = stone.faces()
	for surface: WorldTypes.Surface in decks:
		if surface not in _LOOSE:
			result.append_array(decks[surface].faces())
	return result


## Kiesflächen und Böschungen.
func loose_faces() -> PackedVector3Array:
	var result: PackedVector3Array = verge.faces()
	for surface: WorldTypes.Surface in decks:
		if surface in _LOOSE:
			result.append_array(decks[surface].faces())
	return result


## Ausbesserungen folgen den Stellplätzen, sonst der längsten Kante.
func _choose_look(yard: YardData) -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = hash(yard.outline[0])
	_look = Color(1.0, 1.0, random.randf_range(0.1, 0.95), random.randf())
	_axis = Vector2.RIGHT
	var longest: float = 0.0
	for index: int in yard.outline.size():
		var edge: Vector2 = yard.outline[index] - yard.outline[index - 1]
		if edge.length() > longest:
			longest = edge.length()
			_axis = edge / longest
	if not yard.rows.is_empty():
		_axis = yard.rows[0].along


func _surface(yard: YardData) -> SurfaceBuilder:
	if not decks.has(yard.surface):
		decks[yard.surface] = SurfaceBuilder.new()
	return decks[yard.surface]


func _add_deck(yard: YardData) -> void:
	var target: SurfaceBuilder = _surface(yard)
	var tile: PackedVector2Array = [
		_area.position, Vector2(_area.end.x, _area.position.y), _area.end,
		Vector2(_area.position.x, _area.end.y)
	]
	for part: PackedVector2Array in Geometry2D.intersect_polygons(yard.outline, tile):
		_fill(target, part)


## Folgt den Dreiecken des Geländes, damit die Decke überall gleich hoch darüber liegt.
func _fill(target: SurfaceBuilder, part: PackedVector2Array) -> void:
	var step: float = _world.grid_step
	var bounds: Rect2 = RoadCorridors.bounds_of(part)
	var first: Vector2i = Vector2i(((bounds.position - _area.position) / step).floor())
	var last: Vector2i = Vector2i(((bounds.end - _area.position) / step).ceil())
	var cut: Dictionary[Vector2i, bool] = _border_cells(part, step)
	var corners: Dictionary[Vector2i, int] = {}
	for row: int in range(first.y, last.y):
		for column: int in range(first.x, last.x):
			var cell: Vector2i = Vector2i(column, row)
			var near: Vector2 = _area.position + Vector2(cell) * step
			if not cut.has(cell):
				if Geometry2D.is_point_in_polygon(near + Vector2(step, step) * 0.5, part):
					_add_cell(target, cell, corners, step)
				continue
			var far: Vector2 = near + Vector2(step, step)
			for side: Vector2 in [Vector2(far.x, near.y), Vector2(near.x, far.y)] as Array[Vector2]:
				for piece: PackedVector2Array in Geometry2D.intersect_polygons([near, side, far], part):
					_add_piece(target, piece)


## Rasterfelder, durch die der Umriss läuft.
func _border_cells(part: PackedVector2Array, step: float) -> Dictionary[Vector2i, bool]:
	const SAMPLE: float = 0.4
	var result: Dictionary[Vector2i, bool] = {}
	for index: int in part.size():
		var a: Vector2 = part[index - 1]
		var b: Vector2 = part[index]
		var samples: int = maxi(1, ceili(a.distance_to(b) / SAMPLE))
		for sample: int in samples:
			result[Vector2i(((a.lerp(b, sample / float(samples)) - _area.position) / step).floor())] = true
	return result


func _add_cell(
	target: SurfaceBuilder, cell: Vector2i, corners: Dictionary[Vector2i, int], step: float
) -> void:
	var ring: PackedInt32Array = []
	for offset: Vector2i in [
		Vector2i.ZERO, Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)
	] as Array[Vector2i]:
		var corner: Vector2i = cell + offset
		if not corners.has(corner):
			corners[corner] = _add_point(target, _area.position + Vector2(corner) * step)
		ring.append(corners[corner])
	target.add_triangle(ring[0], ring[1], ring[2])
	target.add_triangle(ring[0], ring[2], ring[3])


func _add_piece(target: SurfaceBuilder, cut: PackedVector2Array) -> void:
	var piece: PackedVector2Array = _with_joint_points(cut)
	var triangles: PackedInt32Array = Polygons.triangulate(piece)
	if triangles.is_empty():
		return
	var first: int = target.vertices.size()
	for point: Vector2 in piece:
		_add_point(target, point)
	for index: int in range(0, triangles.size(), 3):
		var a: int = triangles[index]
		var b: int = triangles[index + 1]
		var c: int = triangles[index + 2]
		if (piece[b] - piece[a]).cross(piece[c] - piece[a]) < 0.0:
			target.add_triangle(first + a, first + c, first + b)
		else:
			target.add_triangle(first + a, first + b, first + c)


## Entlang der Straße folgt die Decke deren Rand in kurzen Schritten; sonst klafft an jedem
## Knick der Fahrbahn ein Spalt.
func _with_joint_points(piece: PackedVector2Array) -> PackedVector2Array:
	const SPACING: float = 0.5
	var result: PackedVector2Array = []
	for index: int in piece.size():
		var a: Vector2 = piece[index - 1]
		var b: Vector2 = piece[index]
		var steps: int = ceili(a.distance_to(b) / SPACING)
		if steps > 1 and _ground.is_yard_joint((a + b) * 0.5):
			for step: int in range(1, steps):
				result.append(a.lerp(b, step / float(steps)))
		result.append(b)
	return result


func _add_point(target: SurfaceBuilder, place: Vector2) -> int:
	target.add_custom(Vector4(0.0, 0.0, _NO_YIELD, _NO_YIELD))
	return target.add_vertex(_ground.deck_at(place) - _origin, _normal_at(place), _axis, _look)


func _normal_at(place: Vector2) -> Vector3:
	const REACH: float = 2.0
	return Vector3(
		_world.height_at(place - Vector2(REACH, 0.0)) - _world.height_at(place + Vector2(REACH, 0.0)),
		REACH * 2.0,
		_world.height_at(place - Vector2(0.0, REACH)) - _world.height_at(place + Vector2(0.0, REACH))
	).normalized()


## Markierte Stellplätze. Der Shader zeichnet die Trennlinien aus der Lage in der Reihe.
func _add_row(row: BayRow, target: SurfaceBuilder) -> void:
	const OVERLAP: float = 0.08
	var length: float = row.bay.x * row.count
	var steps: int = ceili(length / _STEP)
	var half: float = row.bay.y * 0.5
	var first: int = target.vertices.size()
	for step: int in steps + 1:
		var along: float = lerpf(-OVERLAP, length + OVERLAP, step / float(steps))
		for side: int in 3:
			var place: Vector2 = row.origin + row.along * along + row.inward * half * side
			target.add_vertex(
				_ground.deck_at(place) + Vector3.UP * _MARKING_LIFT - _origin, _normal_at(place),
				Vector2((side - 1) * half, along), _look
			)
			target.add_custom(Vector4(half, _BAY_STYLE, row.bay.x, _axis.angle()))
	var is_flipped: bool = row.along.cross(row.inward) < 0.0
	for step: int in steps:
		for side: int in 2:
			var a: int = first + step * 3 + side
			if is_flipped:
				target.add_triangle(a, a + 1, a + 4)
				target.add_triangle(a, a + 4, a + 3)
			else:
				target.add_triangle(a, a + 4, a + 1)
				target.add_triangle(a, a + 3, a + 4)


## Schmaler Streifen unter den Rändern von Straße und Hof. Er schließt die Fuge und die
## haarfeinen Höhenunterschiede dazwischen.
func _add_joints(yard: YardData) -> void:
	## Abstand von der Kante nach außen und Tiefe unter ihr.
	const PROFILE: Array[Vector2] = [Vector2(-0.25, 0.06), Vector2(0.0, 0.012), Vector2(0.4, 0.07)]
	const STEP: float = 1.0
	var target: SurfaceBuilder = _surface(yard)
	var count: int = yard.edges.size()
	for edge: int in count:
		var from: Vector2 = yard.outline[edge]
		var to: Vector2 = yard.outline[(edge + 1) % count]
		if yard.edges[edge] != YardData.Edge.ROAD or not _area.has_point((from + to) * 0.5):
			continue
		var out: Vector2 = yard.outward(edge)
		var steps: int = maxi(1, ceili(from.distance_to(to) / STEP))
		var first: int = target.vertices.size()
		for step: int in steps + 1:
			for low: Vector2 in PROFILE:
				var corner: int = _add_point(target, from.lerp(to, step / float(steps)))
				target.vertices[corner] += Vector3(out.x * low.x, -low.y, out.y * low.x)
		for step: int in steps:
			for side: int in PROFILE.size() - 1:
				var near: int = first + step * PROFILE.size() + side
				target.add_triangle(near, near + 4, near + 1)
				target.add_triangle(near, near + 3, near + 4)


## Einfassung und Böschung entlang der freien Kanten.
func add_verge(yard: YardData) -> void:
	var kerb: float = 0.1 if yard.kind in _KERBED else 0.015
	if yard.surface in _LOOSE:
		kerb = 0.0
	var count: int = yard.edges.size()
	for edge: int in count:
		var from: Vector2 = yard.outline[edge]
		var to: Vector2 = yard.outline[(edge + 1) % count]
		if yard.edges[edge] != YardData.Edge.FREE or not _area.has_point((from + to) * 0.5):
			continue
		_add_rim(from, to, _corner_normal(yard, edge), _corner_normal(yard, edge, true), kerb)


## Querrichtung am Anfang oder Ende einer Kante; an Ecken so geneigt, dass Nachbarn sich treffen.
static func _corner_normal(yard: YardData, edge: int, at_end: bool = false) -> Vector2:
	var count: int = yard.edges.size()
	var own: Vector2 = yard.outward(edge)
	var other: int = (edge + (1 if at_end else count - 1)) % count
	if yard.edges[other] != YardData.Edge.FREE:
		return own
	var neighbour: Vector2 = yard.outward(other)
	return (own + neighbour) / maxf(1.0 + own.dot(neighbour), 0.5)


func _add_rim(from: Vector2, to: Vector2, start: Vector2, end: Vector2, kerb: float) -> void:
	var length: float = from.distance_to(to)
	var steps: int = maxi(1, ceili(length / _STEP))
	var profiles: Array[PackedVector3Array] = []
	for step: int in steps + 1:
		var share: float = step / float(steps)
		profiles.append(_rim_profile(from.lerp(to, share), start.lerp(end, share), kerb))
	for step: int in steps:
		var a: PackedVector3Array = profiles[step]
		var b: PackedVector3Array = profiles[step + 1]
		var run: Rect2 = Rect2(length * step / steps, 0.0, length / steps, 0.0)
		if kerb > 0.0:
			for face: int in 3:
				run.size.y = a[face].distance_to(a[face + 1])
				stone.add_quad(a[face], b[face], b[face + 1], a[face + 1], run)
		var first: int = verge.vertices.size()
		var normal: Vector3 = (a[5] - a[4]).cross(b[4] - a[4]).normalized()
		normal = -normal if normal.y < 0.0 else normal
		for corner: int in 4:
			var side: PackedVector3Array = a if corner in [0, 3] else b
			var point: Vector3 = side[4 if corner < 2 else 5]
			verge.add_vertex(
				point, normal,
				Vector2(point.distance_to(side[4]), run.position.x + (0.0 if corner in [0, 3] else run.size.x)),
				Color(0.0, 1.0, 0.0)
			)
		verge.add_triangle(first, first + 1, first + 2)
		verge.add_triangle(first, first + 2, first + 3)


## Sechs Punkte von der Decke nach außen: Bordstein innen, oben, außen, dann die Böschung.
func _rim_profile(place: Vector2, out: Vector2, kerb: float) -> PackedVector3Array:
	const BELOW_GROUND: float = 0.12
	var level: float = _ground.deck_height_at(place)
	var width: float = _KERB_WIDTH if kerb > 0.0 else 0.0
	var outer: Vector2 = place + out * width
	var foot: Vector2 = place + out * (width + _VERGE_WIDTH)
	var low: float = minf(_ground.height_at(foot), level) - BELOW_GROUND
	var result: PackedVector3Array = []
	for point: Vector3 in [
		Vector3(place.x, level - 0.03, place.y), Vector3(place.x, level + kerb, place.y),
		Vector3(outer.x, level + kerb, outer.y), Vector3(outer.x, level - 0.06, outer.y),
		Vector3(outer.x, level + kerb - 0.03, outer.y), Vector3(foot.x, low, foot.y)
	] as Array[Vector3]:
		result.append(point - _origin)
	return result


## Baumscheibe mit Einfassung und Erde.
func _add_bed(bed: PackedVector2Array) -> void:
	const HEIGHT: float = 0.1
	const WIDTH: float = 0.1
	var middle: Vector2 = (bed[0] + bed[2]) * 0.5
	var top: float = -INF
	for corner: Vector2 in bed:
		top = maxf(top, _ground.deck_height_at(corner) + HEIGHT)
	var inner: PackedVector3Array = []
	for index: int in bed.size():
		var a: Vector2 = bed[index - 1]
		var b: Vector2 = bed[index]
		var along: Vector2 = a.direction_to(b)
		var center: Vector2 = (a + b) * 0.5 + (middle - (a + b) * 0.5).normalized() * WIDTH * 0.5
		stone.add_box(
			Vector3(center.x, top - 0.2, center.y) - _origin,
			Basis(
				Vector3(along.x, 0.0, along.y) * a.distance_to(b) * 0.5, Vector3.UP * 0.2,
				Vector3(-along.y, 0.0, along.x) * WIDTH * 0.5
			), Color.WHITE, SurfaceBuilder.BELOW
		)
		var corner: Vector2 = b.lerp(middle, 0.03)
		inner.append(Vector3(corner.x, top - 0.025, corner.y) - _origin)
	if (inner[2] - inner[0]).cross(inner[1] - inner[0]).y < 0.0:
		inner.reverse()
	soil.add_quad(
		inner[0], inner[1], inner[2], inner[3],
		Rect2(Vector2.ZERO, Vector2(bed[0].distance_to(bed[1]), bed[1].distance_to(bed[2])))
	)
