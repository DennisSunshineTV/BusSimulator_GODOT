class_name KerbPlan
extends RefCounted
## Wo Bordsteine vom Üblichen abweichen: abgesenkt vor Einfahrten und Überwegen, erhöht an
## Haltestellen. Gilt für alle Straßen in und um eine Kachel.


class Span:
	extends RefCounted
	var from: float
	var to: float
	## Höhe im Verhältnis zum normalen Bordstein.
	var height: float
	## Haltestelle, für die der Bord erhöht ist, sonst [code]null[/code].
	var platform: StopPlatform


const LOWERED: float = 0.22
const RAISED: float = 1.5
## Länge der Übergangssteine.
const SLOPE: float = 0.9
## An der Bustür bleibt der Bord hoch, auch wenn daneben eine Einfahrt liegt.
const _DOOR_REACH: float = 1.2
## Schmalere Zugänge führen nur zu Fußwegen.
const _LEAST_ENTRY: float = 2.2
const _WIDEST_ENTRY: float = 10.0
const _REACH: float = 9.0

## Je Straßennummer und Seite (0 links, 1 rechts).
var _spans: Dictionary[Vector2i, Array] = {}


static func create(index: WorldIndex, tile: Vector2i) -> KerbPlan:
	var plan: KerbPlan = KerbPlan.new()
	var yards: Dictionary[YardData, bool] = {}
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			var near: Vector2i = tile + Vector2i(x, y)
			for plot: Plot in index.plots.of(near):
				for patch: Plot.Patch in plot.patches:
					if patch.is_entry:
						plan._add_entry(index, patch.corners[0], patch.corners[1])
			for yard: YardData in WorldIndex.items(index.yards, near):
				yards[yard] = true
			for point: WorldPoint in WorldIndex.items(index.points, near):
				if point.kind == WorldTypes.PointKind.CROSSING:
					plan._add_crossing(index, Vector2(point.position.x, point.position.z))
			for platform: StopPlatform in WorldIndex.items(index.platforms, near):
				plan._add_platform(platform)
	for yard: YardData in yards:
		for edge: int in yard.edges.size():
			if yard.edges[edge] == YardData.Edge.ROAD:
				plan._add_entry(index, yard.outline[edge], yard.outline[(edge + 1) % yard.outline.size()])
	return plan


func spans(road: int, is_right: bool) -> Array[Span]:
	var result: Array[Span] = []
	result.assign(_spans.get(Vector2i(road, int(is_right)), []) as Array)
	return result


## Höhe des Bordsteins an einer Stelle im Verhältnis zum normalen.
func height_at(road: int, is_right: bool, distance: float) -> float:
	var height: float = 1.0
	var lowered: float = 0.0
	var door: float = 0.0
	for span: Span in spans(road, is_right):
		var beyond: float = maxf(span.from - distance, distance - span.to)
		var share: float = 1.0 - clampf(beyond / SLOPE, 0.0, 1.0)
		if span.height < 1.0:
			lowered = maxf(lowered, share)
		else:
			height = maxf(height, lerpf(1.0, span.height, share))
			var away: float = absf(distance - span.platform.door) - _DOOR_REACH
			door = maxf(door, 1.0 - clampf(away / SLOPE, 0.0, 1.0))
	return lerpf(height, LOWERED, minf(lowered, 1.0 - door))


## Breite des Gehwegs samt Warteplätzen.
func walk_at(road: int, is_right: bool, distance: float, usual: float) -> float:
	for span: Span in spans(road, is_right):
		if span.platform != null and distance > span.from - SLOPE and distance < span.to + SLOPE:
			return span.platform.width_at(distance)
	return usual


## Stellen, an denen der Bordstein einen eigenen Querschnitt braucht.
func cuts(road: int, is_right: bool) -> PackedFloat32Array:
	var result: PackedFloat32Array = []
	for span: Span in spans(road, is_right):
		result.append_array([span.from - SLOPE, span.from, span.to, span.to + SLOPE])
		if span.platform != null:
			var door: float = span.platform.door
			result.append_array([
				door - _DOOR_REACH - SLOPE, door - _DOOR_REACH, door + _DOOR_REACH, door + _DOOR_REACH + SLOPE
			])
	return result


## Zufahrt zwischen zwei Punkten am äußeren Gehwegrand.
func _add_entry(index: WorldIndex, from: Vector2, to: Vector2) -> void:
	const MARGIN: float = 0.15
	var width: float = from.distance_to(to)
	if width < _LEAST_ENTRY or width > _WIDEST_ENTRY:
		return
	var first: RoadSpot = index.road_spot(from.lerp(to, 0.05), _REACH)
	var second: RoadSpot = index.road_spot(from.lerp(to, 0.95), _REACH)
	if first == null or second == null or first.number != second.number:
		return
	if signf(first.offset) != signf(second.offset):
		return
	_add(
		first, minf(first.distance, second.distance) - MARGIN,
		maxf(first.distance, second.distance) + MARGIN, LOWERED
	)


func _add_crossing(index: WorldIndex, place: Vector2) -> void:
	const HALF: float = 1.9
	var spot: RoadSpot = index.road_spot(place, _REACH)
	if spot == null:
		return
	for side: float in [-1.0, 1.0] as Array[float]:
		spot.offset = side
		_add(spot, spot.distance - HALF, spot.distance + HALF, LOWERED)


func _add_platform(platform: StopPlatform) -> void:
	var span: Span = Span.new()
	span.from = platform.from
	span.to = platform.to
	span.height = RAISED
	span.platform = platform
	_store(Vector2i(platform.number, int(platform.side > 0.0)), span)


## Am Straßenende bleibt der Bordstein normal hoch, damit er an die Kreuzung passt.
func _add(spot: RoadSpot, from: float, to: float, height: float) -> void:
	var span: Span = Span.new()
	span.from = maxf(from, SLOPE)
	span.to = minf(to, spot.geometry.length() - SLOPE)
	span.height = height
	if span.to - span.from > 0.6:
		_store(Vector2i(spot.number, int(spot.offset > 0.0)), span)


func _store(key: Vector2i, span: Span) -> void:
	if not _spans.has(key):
		_spans[key] = []
	_spans[key].append(span)
