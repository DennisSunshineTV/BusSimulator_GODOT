class_name WaterChannels
extends RefCounted
## Bäche und Teiche rund um eine Kachel. Wo sich zwei Gewässer treffen, öffnet sich das Ufer.


## Abschnitt eines Bachs.
class Part:
	extends RefCounted
	var from: Vector3
	var to: Vector3
	var half: float


var lines: Array[LinearFeature] = []

var _parts: Dictionary[LinearFeature, Array] = {}
var _ponds: Array[BasinData] = []


func _init(index: WorldIndex, tile: Vector2i) -> void:
	var area: Rect2 = WorldStreamer.tile_rect(tile).grow(20.0)
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			for entry: Array in WorldIndex.items(index.lines, tile + Vector2i(x, y)):
				_add_part(entry[0] as LinearFeature, entry[1] as int, area)
	for basin: BasinData in WorldIndex.items(index.basins, tile):
		if basin.kind == BasinData.Kind.POND:
			_ponds.append(basin)


func _add_part(line: LinearFeature, step: int, area: Rect2) -> void:
	if line.kind != WorldTypes.LineKind.STREAM:
		return
	var part: Part = Part.new()
	part.from = line.points[step]
	part.to = line.points[step + 1]
	part.half = line.width * 0.5
	if not area.has_point(Vector2(part.from.x, part.from.z)):
		return
	if not _parts.has(line):
		_parts[line] = []
		lines.append(line)
	_parts[line].append(part)


## Abstand zur Uferlinie des nächsten Gewässers außer [param own] (innen negativ) und dessen
## Wasserspiegel.
func nearest(own: Resource, at: Vector3) -> Vector2:
	const POND_REACH: float = 2.0
	var best: Vector2 = Vector2(INF, 0.0)
	var place: Vector2 = Vector2(at.x, at.z)
	for line: LinearFeature in lines:
		if line == own:
			continue
		for part: Part in _parts[line]:
			var from: Vector2 = Vector2(part.from.x, part.from.z)
			var to: Vector2 = Vector2(part.to.x, part.to.z)
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(place, from, to)
			var distance: float = closest.distance_to(place) - part.half
			if distance < best.x:
				var share: float = from.distance_to(closest) / maxf(from.distance_to(to), 0.01)
				best = Vector2(distance, lerpf(part.from.y, part.to.y, share))
	for pond: BasinData in _ponds:
		if pond != own and pond.bounds.grow(POND_REACH).has_point(place):
			var distance: float = pond.distance_to(place)
			if distance < best.x:
				best = Vector2(distance, pond.level)
	return best


## Ob ein Bach an dieser Stelle schon ganz in einem Teich steht.
func is_submerged(at: Vector3) -> bool:
	const DEEP: float = -1.2
	var place: Vector2 = Vector2(at.x, at.z)
	for pond: BasinData in _ponds:
		if pond.contains(place) and pond.distance_to(place) < DEEP:
			return true
	return false
