class_name HedgeMesher
extends RefCounted
## Geschnittene Hecken. Ein vorgefertigtes Stück mit Blatttextur und herausragenden Zweigen wird
## entlang der Grenze aneinandergereiht; Drehung und Höhe verbergen die Wiederholung.

const _SEGMENT: float = 1.1
## In der Ferne deckt ein glattes Stück so viele Segmente ab.
const _FAR_STEPS: int = 6
const _HALF_WIDTH: float = 0.32
## Nennhöhen der vorgefertigten Stücke; dazwischen wird gestreckt.
const _HEIGHTS: Array[float] = [1.0, 1.65]
const _TINTS: Array[Color] = [Color(0.78, 0.86, 0.72), Color(1.0, 1.0, 0.92)]
## Zweigkarten je Meter Hecke und Querschnittskante.
const _SPRIGS: float = 6.0

var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _rings: Array[PackedVector3Array] = []
var _normals: PackedVector3Array = []
var _height: float


## Zahl der vorgefertigten Stücke: Heckenart mal Nennhöhe.
static func variants() -> int:
	return PlotMaterials.Hedge.size() * _HEIGHTS.size()


## [param variant] zählt erst die Heckenarten, dann die Höhen.
func _init(variant: int) -> void:
	_random.seed = 7 + variant
	_height = _HEIGHTS[floori(variant / float(PlotMaterials.Hedge.size()))]
	var profile: PackedVector2Array = _profile(_HALF_WIDTH, _height)
	for step: int in 3:
		var ring: PackedVector3Array = []
		for point: Vector2 in profile:
			# Die Enden bleiben glatt, damit Stücke lückenlos aneinanderpassen.
			var is_free: bool = step == 1 and point.y > 0.05
			var wobble: Vector2 = Vector2(
				_random.randf_range(-0.04, 0.04), _random.randf_range(-0.035, 0.035)
			) if is_free else Vector2.ZERO
			ring.append(Vector3(step * 0.5 * _SEGMENT, point.y + wobble.y, point.x + wobble.x))
		_rings.append(ring)
	for index: int in profile.size():
		var before: Vector2 = profile[maxi(index - 1, 0)]
		var after: Vector2 = profile[mini(index + 1, profile.size() - 1)]
		var tangent: Vector2 = (after - before).normalized()
		_normals.append(Vector3(0.0, tangent.x, -tangent.y))


## Querschnitt von links unten über die Krone nach rechts unten.
static func _profile(half: float, height: float) -> PackedVector2Array:
	return [
		Vector2(-half * 0.95, -0.3), Vector2(-half * 1.05, height * 0.5), Vector2(-half * 0.95, height - 0.12),
		Vector2(-half * 0.62, height), Vector2(half * 0.62, height), Vector2(half * 0.95, height - 0.12),
		Vector2(half * 1.05, height * 0.5), Vector2(half * 0.95, -0.3)
	]


func build_body() -> SurfaceBuilder:
	var target: SurfaceBuilder = SurfaceBuilder.new()
	var count: int = _normals.size()
	for ring: PackedVector3Array in _rings:
		for index: int in count:
			target.add_vertex(ring[index], _normals[index], Vector2(ring[index].x, ring[index].y))
	for step: int in _rings.size() - 1:
		for index: int in count - 1:
			var at: int = step * count + index
			target.add_triangle(at, at + count, at + count + 1)
			target.add_triangle(at, at + count + 1, at + 1)
	_add_cap(target, _rings[0], Vector3.LEFT)
	_add_cap(target, _rings[-1], Vector3.RIGHT)
	return target


## Glattes Stück von x = -0,5 bis 0,5 ohne Mulden, an beiden Enden geschlossen.
func build_far_body() -> SurfaceBuilder:
	const KEPT: PackedInt32Array = [0, 2, 3, 4, 5, 7]
	var target: SurfaceBuilder = SurfaceBuilder.new()
	var ends: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	for index: int in KEPT:
		for end: int in 2:
			var point: Vector3 = _rings[0][index]
			point.x = end - 0.5
			ends[end].append(point)
			target.add_vertex(point, _normals[index], Vector2(point.x, point.y))
	for index: int in KEPT.size() - 1:
		var at: int = index * 2
		target.add_triangle(at, at + 1, at + 3)
		target.add_triangle(at, at + 3, at + 2)
	_add_cap(target, ends[0], Vector3.LEFT)
	_add_cap(target, ends[1], Vector3.RIGHT)
	return target


static func _add_cap(target: SurfaceBuilder, ring: PackedVector3Array, normal: Vector3) -> void:
	var first: int = target.vertices.size()
	for point: Vector3 in ring:
		target.add_vertex(point, normal, Vector2(point.z, point.y))
	for index: int in range(1, ring.size() - 1):
		if normal.x > 0.0:
			target.add_triangle(first, first + index + 1, first + index)
		else:
			target.add_triangle(first, first + index, first + index + 1)


## Einzelne Zweige brechen die glatten Kanten.
func build_sprigs(kind: PlotMaterials.Hedge) -> SurfaceBuilder:
	var target: SurfaceBuilder = SurfaceBuilder.new()
	var size: float = 0.36 if kind == PlotMaterials.Hedge.EVERGREEN else 0.52
	var last: int = _normals.size() - 2
	for step: int in _rings.size() - 1:
		for band: int in last + 1:
			var share: float = 0.6 if band >= 2 and band <= last - 2 else 1.0
			for _card: int in roundi(_SPRIGS * _SEGMENT * 0.5 * share):
				var u: float = _random.randf()
				var v: float = _random.randf()
				var low: Vector3 = _rings[step][band].lerp(_rings[step + 1][band], u)
				var high: Vector3 = _rings[step][band + 1].lerp(_rings[step + 1][band + 1], u)
				var out: Vector3 = _normals[band].lerp(_normals[band + 1], v).normalized()
				_add_sprig(target, low.lerp(high, v), out, size)
	return target


func _add_sprig(target: SurfaceBuilder, place: Vector3, out: Vector3, size: float) -> void:
	var growth: Vector3 = (
		Vector3.UP * _random.randf_range(0.5, 1.0) + out * _random.randf_range(0.25, 0.7)
		+ Vector3.RIGHT * _random.randf_range(-0.6, 0.6)
	).normalized()
	var right: Vector3 = growth.cross(out)
	if right.length_squared() < 0.01:
		right = Vector3.RIGHT
	right = (right.normalized() + out * _random.randf_range(-0.35, 0.35)).normalized()
	var extent: float = size * _random.randf_range(0.75, 1.15)
	var foot: Vector3 = place - growth * extent * 0.62 + out * 0.02
	var shade: float = _random.randf()
	var first: int = target.vertices.size()
	for corner: Vector2 in [
		Vector2(-0.5, 1.0), Vector2(0.5, 1.0), Vector2(0.5, 0.0), Vector2(-0.5, 0.0)
	] as Array[Vector2]:
		var at: Vector3 = foot + right * corner.x * extent + growth * corner.y * extent
		target.add_vertex(
			at, (out + Vector3.UP * 0.25).normalized(), Vector2(corner.x + 0.5, 1.0 - corner.y),
			Color(shade, clampf(at.y / _height, 0.0, 1.0), corner.y)
		)
	target.add_triangle(first, first + 1, first + 2)
	target.add_triangle(first, first + 2, first + 3)


## Reiht Heckenstücke entlang einer Grenze auf.
static func plant(canvas: PlotCanvas, ground: GroundLevel, border: Plot.Border) -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = hash(border.from)
	var kind: int = (
		PlotMaterials.Hedge.EVERGREEN if border.look % 5 < 3 else PlotMaterials.Hedge.BEECH
	)
	var level: int = 0 if border.height < 1.3 else 1
	var variant: int = level * PlotMaterials.Hedge.size() + kind
	var width: float = 0.9 + (border.look >> 3) % 4 * 0.08
	var steps: int = maxi(1, roundi(border.from.distance_to(border.to) / _SEGMENT))
	var from: Vector3 = ground.at(border.from)
	for step: int in steps:
		var to: Vector3 = ground.at(border.from.lerp(border.to, (step + 1.0) / steps))
		var along: Vector3 = (to - from) / _SEGMENT
		var side: Vector3 = Vector3(-along.z, 0.0, along.x).normalized() * width
		var rise: Vector3 = Vector3.UP * border.height / _HEIGHTS[level]
		var stand: Transform3D = Transform3D(Basis(along, rise, side), from)
		if random.randf() < 0.5:
			stand = Transform3D(Basis(-along, rise, -side), to)
		var tint: Color = _TINTS[kind] * random.randf_range(0.93, 1.05)
		canvas.place(PlotKit.HEDGE + variant, stand, tint)
		canvas.place(PlotKit.SPRIGS + variant, stand, Color(random.randf_range(0.7, 1.0), 1.0, 1.0))
		from = to
	for first: int in range(0, steps, _FAR_STEPS):
		var last: int = mini(first + _FAR_STEPS, steps)
		var start: Vector3 = ground.at(border.from.lerp(border.to, first / float(steps)))
		var along: Vector3 = ground.at(border.from.lerp(border.to, last / float(steps))) - start
		canvas.place(PlotKit.FAR_HEDGE + variant, Transform3D(
			Basis(
				along, Vector3.UP * border.height / _HEIGHTS[level],
				Vector3(-along.z, 0.0, along.x).normalized() * width
			), start + along * 0.5
		), _TINTS[kind] * 0.99)
