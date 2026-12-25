class_name FeatureCollector
extends RefCounted
## Liest Linienobjekte aus OSM: Bäche, Zäune, Mauern, Hecken und Stromleitungen.

const _BARRIERS: Array[WorldTypes.LineKind] = [
	WorldTypes.LineKind.FENCE, WorldTypes.LineKind.WALL, WorldTypes.LineKind.HEDGE,
]

var lines: Array[LinearFeature] = []
## Verrohrte Bachstücke unter Straßen und Orten.
var stream_tunnels: Array[PackedVector2Array] = []

var _extract: OsmExtract
var _bounds: Rect2


func _init(extract: OsmExtract, bounds: Rect2) -> void:
	_extract = extract
	_bounds = bounds


func collect(ground: GroundBuilder) -> void:
	for way: OsmExtract.Way in _extract.ways.values():
		if way.tag("waterway") in ["stream", "ditch", "drain", "river"] and way.tag("tunnel") not in ["", "no"]:
			var tunnel: PackedVector2Array = _extract.line_of(way)
			if tunnel.size() > 1:
				stream_tunnels.append(tunnel)
		var kind: int = _line_kind(way)
		if kind < 0:
			continue
		var line: PackedVector2Array = _extract.line_of(way)
		var current: PackedVector3Array = []
		for point: Vector2 in line:
			if _bounds.has_point(point):
				current.append(Vector3(point.x, ground.height_at(point), point.y))
			else:
				_add_line(kind, current, way)
				current = []
		_add_line(kind, current, way)


## Unterbricht Zäune, Mauern und Hecken, wo Straßen hindurchführen.
func open_roads(roadside: RoadsideIndex) -> void:
	var result: Array[LinearFeature] = []
	for line: LinearFeature in lines:
		if line.kind in _BARRIERS:
			result.append_array(_pieces_beside_roads(line, roadside))
		else:
			result.append(line)
	lines = result


## Teile einer Linie neben allen Straßen. Ragt sie nur etwas über den Fahrbahnrand, rückt sie zur
## Seite.
static func _pieces_beside_roads(line: LinearFeature, roadside: RoadsideIndex) -> Array[LinearFeature]:
	const STEP: float = 0.25
	const GAP: float = 0.25
	const FARTHEST: float = 0.7
	const SPACING: float = 1.5
	const SHORTEST: float = 0.6
	const SPECK: float = 0.05
	var pieces: Array[PackedVector3Array] = [PackedVector3Array()]
	var before: Vector3 = line.points[0]
	var was_moved: bool = false
	var is_changed: bool = false
	for index: int in line.points.size():
		var from: Vector3 = line.points[maxi(index - 1, 0)]
		var to: Vector3 = line.points[index]
		var parts: int = maxi(ceili(from.distance_to(to) / STEP), 1)
		for part: int in range(1, parts + 1):
			var place: Vector3 = from.lerp(to, part / float(parts))
			var is_moved: bool = roadside.is_on_road(_flat(place), GAP)
			var piece: PackedVector3Array = pieces[-1]
			if is_moved:
				is_changed = true
				var beside: Vector2 = roadside.off_roads(_flat(place), GAP, GAP)
				if beside.distance_to(_flat(place)) > FARTHEST:
					if not piece.is_empty():
						if piece[-1].distance_to(before) > SPECK:
							piece.append(before)
						pieces[-1] = piece
						pieces.append(PackedVector3Array())
					continue
				place = Vector3(beside.x, place.y, beside.y)
			# Neben der Straße genügen die Eckpunkte und die Schnittstellen.
			var is_needed: bool = part == parts or is_moved != was_moved
			if is_moved and not piece.is_empty():
				is_needed = is_needed or piece[-1].distance_to(place) > SPACING
			if piece.is_empty() or (is_needed and piece[-1].distance_to(place) > SPECK):
				piece.append(place)
				pieces[-1] = piece
			before = place
			was_moved = is_moved
	if not is_changed:
		return [line]
	var result: Array[LinearFeature] = []
	for piece: PackedVector3Array in pieces:
		if piece.size() < 2 or piece[0].distance_to(piece[-1]) < SHORTEST:
			continue
		var part_line: LinearFeature = LinearFeature.new()
		part_line.kind = line.kind
		part_line.width = line.width
		part_line.points = piece
		result.append(part_line)
	return result


static func _flat(place: Vector3) -> Vector2:
	return Vector2(place.x, place.z)


func streams() -> Array[LinearFeature]:
	return lines.filter(
		func(line: LinearFeature) -> bool: return line.kind == WorldTypes.LineKind.STREAM
	)


static func _line_kind(way: OsmExtract.Way) -> int:
	if way.tag("tunnel") not in ["", "no"]:
		return -1
	match way.tag("waterway"):
		"river", "stream", "ditch", "drain", "canal":
			return WorldTypes.LineKind.STREAM
	match way.tag("barrier"):
		"fence": return WorldTypes.LineKind.FENCE
		"wall", "retaining_wall", "city_wall": return WorldTypes.LineKind.WALL
		"hedge": return WorldTypes.LineKind.HEDGE
	match way.tag("power"):
		"line": return WorldTypes.LineKind.POWER_MAJOR
		"minor_line": return WorldTypes.LineKind.POWER_MINOR
	return -1


func _add_line(kind: int, line: PackedVector3Array, way: OsmExtract.Way) -> void:
	if line.size() < 2:
		return
	var feature: LinearFeature = LinearFeature.new()
	feature.kind = kind as WorldTypes.LineKind
	feature.points = line
	if feature.kind == WorldTypes.LineKind.STREAM:
		match way.tag("waterway"):
			"river": feature.width = 7.0
			"stream", "canal": feature.width = 1.6
			_: feature.width = 0.8
		if way.tag("width").is_valid_float():
			feature.width = clampf(way.tag("width").to_float(), 0.5, 30.0)
	lines.append(feature)
