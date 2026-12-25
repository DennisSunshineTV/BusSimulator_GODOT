class_name GravePlanner
extends RefCounted
## Legt Friedhöfe an: Grabreihen zwischen den Wegen, eine Hecke ringsum und alte Bäume.

## Abstand der Reihen und der Gräber darin.
const _ROW: float = 3.7
const _COLUMN: float = 1.45
const _OLD_ROW: float = 2.6
const _OLD_COLUMN: float = 1.6
## Alle so vielen Plätze bleibt ein schmaler Gang.
const _BLOCK: int = 11
const _RIM: float = 3.4

var _fixtures: FixturePlanner
var _points: PointBuilder
var _features: FeatureCollector
var _yards: YardPlanner
var _ground: GroundBuilder
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(
	fixtures: FixturePlanner, points: PointBuilder, features: FeatureCollector, yards: YardPlanner,
	ground: GroundBuilder
) -> void:
	_fixtures = fixtures
	_points = points
	_features = features
	_yards = yards
	_ground = ground


func plan(areas: Array[OsmExtract.Area], bounds: Rect2) -> void:
	for area: OsmExtract.Area in areas:
		if area.tag("landuse") != "cemetery" and area.tag("amenity") != "grave_yard":
			continue
		if not bounds.encloses(RoadCorridors.bounds_of(area.outer)):
			continue
		_random.seed = area.id
		_add_graves(area)
		_plant_trees(area.outer)
		_enclose(area.outer)


func _add_graves(area: OsmExtract.Area) -> void:
	var is_old: bool = area.tag("religion") == "jewish"
	var pitch: Vector2 = Vector2(_OLD_COLUMN, _OLD_ROW) if is_old else Vector2(_COLUMN, _ROW)
	var axis: Vector2 = _longest_direction(area.outer)
	var side: Vector2 = axis.orthogonal()
	var frame: Transform2D = Transform2D(axis, side, Vector2.ZERO)
	var local: Rect2 = RoadCorridors.bounds_of(frame.affine_inverse() * area.outer)
	for row: int in floori(local.size.y / pitch.y):
		var column: int = 0
		var filled: float = _random.randf_range(0.45, 0.98)
		while column < floori(local.size.x / pitch.x):
			var is_wide: bool = not is_old and _random.randf() < 0.3
			var width: int = 2 if is_wide else 1
			var spot: Vector2 = frame * (
				local.position + Vector2(column + width * 0.5, row + 0.5) * pitch
			)
			var is_gang: bool = column % _BLOCK + width > _BLOCK - 1
			column += width
			if is_gang or _random.randf() > filled or not _has_room(spot, area.outer, width * pitch.x * 0.5):
				continue
			var kind: Fixture.Kind = Fixture.Kind.WIDE_GRAVE if is_wide else Fixture.Kind.GRAVE
			_fixtures.add(Fixture.Kind.OLD_GRAVE if is_old else kind, spot, side)


## Ob ein Grab samt Abstand auf freiem Rasen liegt.
func _has_room(spot: Vector2, outline: PackedVector2Array, half: float) -> bool:
	const LENGTH: float = 1.5
	if not Geometry2D.is_point_in_polygon(spot, outline):
		return false
	for index: int in outline.size():
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
			spot, outline[index - 1], outline[index]
		)
		if closest.distance_to(spot) < _RIM:
			return false
	return (
		_fixtures.is_clear(spot, maxf(half, LENGTH)) and _points.houses.is_free(spot, 3.0)
		and _yards.placed.find(spot) < 0
	)


static func _longest_direction(outline: PackedVector2Array) -> Vector2:
	var best: Vector2 = Vector2.RIGHT
	for index: int in outline.size():
		var step: Vector2 = outline[index] - outline[index - 1]
		if step.length_squared() > best.length_squared():
			best = step
	return best.normalized()


## Einzelne große Bäume am Rand.
func _plant_trees(outline: PackedVector2Array) -> void:
	const SPACING: float = 17.0
	const INSET: float = 2.0
	for ring: PackedVector2Array in Geometry2D.offset_polygon(outline, -INSET):
		for index: int in ring.size():
			var length: float = ring[index - 1].distance_to(ring[index])
			for step: int in floori(length / SPACING):
				var place: Vector2 = ring[index - 1].move_toward(ring[index], (step + 0.5) * SPACING)
				if _random.randf() < 0.55 and _fixtures.is_clear(place, 2.0) and _points.houses.is_free(place, 5.0):
					_points.add_point(WorldTypes.PointKind.TREE, place, Vector2.ZERO)


## Hecke am Umriss, offen an Wegen und dort, wo die Karte schon Zaun oder Mauer kennt.
func _enclose(outline: PackedVector2Array) -> void:
	const STEP: float = 1.0
	const INSET: float = 0.7
	const SHORTEST: int = 4
	var barriers: Array[LinearFeature] = _features.lines.filter(
		func(line: LinearFeature) -> bool: return line.kind in [
			WorldTypes.LineKind.FENCE, WorldTypes.LineKind.WALL, WorldTypes.LineKind.HEDGE
		]
	)
	for ring: PackedVector2Array in Geometry2D.offset_polygon(outline, -INSET):
		var run: PackedVector3Array = []
		for index: int in ring.size() + 1:
			var a: Vector2 = ring[(index - 1 + ring.size()) % ring.size()]
			var b: Vector2 = ring[index % ring.size()]
			var steps: int = maxi(1, roundi(a.distance_to(b) / STEP))
			for step: int in steps:
				var place: Vector2 = a.lerp(b, step / float(steps))
				if index < ring.size() and _is_open(place, barriers):
					run.append(Vector3(place.x, _ground.height_at(place), place.y))
					continue
				if run.size() > SHORTEST:
					_add_hedge(run)
				run = []


func _is_open(place: Vector2, barriers: Array[LinearFeature]) -> bool:
	const GAP: float = 2.5
	if not _fixtures.is_clear(place, 0.8):
		return false
	for line: LinearFeature in barriers:
		for index: int in range(1, line.points.size()):
			var a: Vector2 = Vector2(line.points[index - 1].x, line.points[index - 1].z)
			var b: Vector2 = Vector2(line.points[index].x, line.points[index].z)
			if Geometry2D.get_closest_point_to_segment(place, a, b).distance_to(place) < GAP:
				return false
	return true


## Fasst gerade Strecken zusammen, damit die Hecke nicht in Meterstücke zerfällt.
func _add_hedge(run: PackedVector3Array) -> void:
	const LONGEST: int = 12
	var hedge: LinearFeature = LinearFeature.new()
	hedge.kind = WorldTypes.LineKind.HEDGE
	var kept: PackedVector3Array = [run[0]]
	var since: int = 0
	for index: int in range(1, run.size() - 1):
		since += 1
		var turn: float = absf(
			(run[index] - run[index - 1]).signed_angle_to(run[index + 1] - run[index], Vector3.UP)
		)
		if turn > 0.05 or since >= LONGEST:
			kept.append(run[index])
			since = 0
	kept.append(run[-1])
	hedge.points = kept
	_features.lines.append(hedge)
