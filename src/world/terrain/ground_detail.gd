class_name GroundDetail
extends RefCounted
## Feines Raster einer Kachel: wo befestigt ist und wie hoch Bankette über dem Gelände liegen.
##
## Die Weltkarte kennt nur vier Meter große Felder. Damit Gras bis an Bordstein und Hauswand
## wächst, wird jede Kachel beim Laden aus Straßen und Grundrissen nachgezeichnet.

## Bedeutung eines Felds; 0 überlässt die Bodenart der Weltkarte.
enum Cover { OPEN, VERGE, PAVED }

const STEP: float = 0.5
const CELLS: int = 512
## Rohwerte je Feld: Bedeutung und Höhe über dem Gelände.
const BYTES: int = 2
const _LIFT_SCALE: float = 100.0
## Pflanzen halten so viel Abstand zu Hauswänden und Gehwegen; ihre Blätter ragen darüber hinaus.
const _WALL_GAP: float = 0.15
const _WALK_GAP: float = 0.12

var tile: Vector2i
var data: PackedByteArray = []

var _world: WorldData
var _origin: Vector2


func _init(world: WorldData, p_tile: Vector2i) -> void:
	_world = world
	tile = p_tile
	_origin = WorldStreamer.tile_rect(tile).position
	data.resize(CELLS * CELLS * BYTES)


## Zeichnet alles ein, was in der Kachel liegt oder aus den Nachbarkacheln hineinragt.
static func create(world: WorldData, index: WorldIndex, p_tile: Vector2i) -> GroundDetail:
	var detail: GroundDetail = GroundDetail.new(world, p_tile)
	var parts: Dictionary[Vector3i, bool] = {}
	var junctions: Array[RoadJunction] = []
	var buildings: Array[BuildingData] = []
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			var near: Vector2i = p_tile + Vector2i(x, y)
			for part: Vector3i in WorldIndex.items(index.roads, near):
				parts[part] = true
			junctions.append_array(WorldIndex.items(index.junctions, near))
			buildings.append_array(WorldIndex.items(index.buildings, near))
	# Erst die Bankette, dann alles Befestigte: Es hat Vorrang.
	for part: Vector3i in parts:
		detail._add_road_verges(index.geometries[part.x], part.y, part.z)
	for junction: RoadJunction in junctions:
		detail._add_corner_verges(junction)
	for part: Vector3i in parts:
		detail._pave_road(index.geometries[part.x], part.y, part.z)
	for junction: RoadJunction in junctions:
		detail._pave_junction(junction)
	for building: BuildingData in buildings:
		for outline: PackedVector2Array in Geometry2D.offset_polygon(building.footprint, _WALL_GAP):
			detail.fill(outline, Cover.PAVED)
	return detail


func cover_at(place: Vector2) -> Cover:
	var cell: Vector2i = Vector2i(((place - _origin) / STEP).floor())
	if not Rect2i(0, 0, CELLS, CELLS).has_point(cell):
		return Cover.OPEN
	return data[(cell.y * CELLS + cell.x) * BYTES] as Cover


func lift_at(place: Vector2) -> float:
	var cell: Vector2i = Vector2i(((place - _origin) / STEP).floor())
	if not Rect2i(0, 0, CELLS, CELLS).has_point(cell):
		return 0.0
	return data[(cell.y * CELLS + cell.x) * BYTES + 1] / _LIFT_SCALE


func to_image() -> Image:
	return Image.create_from_data(CELLS, CELLS, false, Image.FORMAT_RG8, data)


## Füllt ein Vieleck in Weltkoordinaten.
func fill(outline: PackedVector2Array, cover: Cover) -> void:
	var points: PackedVector2Array = []
	var low: float = INF
	var high: float = -INF
	for point: Vector2 in outline:
		var local: Vector2 = (point - _origin) / STEP - Vector2(0.5, 0.5)
		points.append(local)
		low = minf(low, local.y)
		high = maxf(high, local.y)
	for row: int in range(maxi(0, ceili(low)), mini(CELLS - 1, floori(high)) + 1):
		var crossings: PackedFloat32Array = []
		for index: int in points.size():
			var a: Vector2 = points[index - 1]
			var b: Vector2 = points[index]
			if (a.y <= row) != (b.y <= row):
				crossings.append(a.x + (row - a.y) / (b.y - a.y) * (b.x - a.x))
		crossings.sort()
		for pair: int in range(0, crossings.size() - 1, 2):
			var first: int = maxi(0, ceili(crossings[pair]))
			var last: int = mini(CELLS - 1, floori(crossings[pair + 1]))
			for column: int in range(first, last + 1):
				data[(row * CELLS + column) * BYTES] = cover


func _pave_road(geometry: RoadGeometry, from: int, to: int) -> void:
	var half: float = geometry.segment.width * 0.5
	var left: float = -half - geometry.segment.sidewalk_left - _WALK_GAP
	var right: float = half + geometry.segment.sidewalk_right + _WALK_GAP
	for step: int in range(from, to):
		var outline: PackedVector2Array = []
		for corner: Vector2 in [
			Vector2(step, left), Vector2(step, right), Vector2(step + 1, right), Vector2(step + 1, left)
		] as Array[Vector2]:
			var place: Vector3 = (
				geometry.points[int(corner.x)] + geometry.sides[int(corner.x)] * corner.y
			)
			outline.append(Vector2(place.x, place.z))
		fill(outline, Cover.PAVED)


func _pave_junction(junction: RoadJunction) -> void:
	var outline: PackedVector2Array = []
	for point: Vector3 in junction.outline:
		outline.append(Vector2(point.x, point.z))
	fill(outline, Cover.PAVED)
	for number: int in junction.corners.size():
		var corner: PackedVector3Array = junction.corners[number]
		var walks: Vector2 = junction.corner_sidewalks[number]
		if corner.size() < 2 or maxf(walks.x, walks.y) <= 0.0:
			continue
		var outward: PackedVector3Array = RoadLayer.corner_directions(corner)
		for step: int in corner.size() - 1:
			var strip: PackedVector2Array = []
			for index: int in [step, step + 1] as Array[int]:
				strip.append(Vector2(corner[index].x, corner[index].z))
			for index: int in [step + 1, step] as Array[int]:
				var width: float = lerpf(walks.x, walks.y, index / (corner.size() - 1.0)) + _WALK_GAP
				var place: Vector3 = corner[index] + outward[index] * width
				strip.append(Vector2(place.x, place.z))
			fill(strip, Cover.PAVED)


func _add_road_verges(geometry: RoadGeometry, from: int, to: int) -> void:
	var segment: RoadSegment = geometry.segment
	if segment.bridge or segment.tunnel:
		return
	for side: float in [-1.0, 1.0] as Array[float]:
		var walk: float = segment.sidewalk_right if side > 0.0 else segment.sidewalk_left
		var line: PackedVector3Array = []
		var outward: PackedVector3Array = []
		var widths: PackedFloat32Array = []
		for index: int in range(from, to + 1):
			line.append(geometry.points[index] + geometry.sides[index] * segment.width * 0.5 * side)
			outward.append(geometry.sides[index] * side)
			widths.append(walk)
		_add_verge(line, outward, widths, RoadLayer.verge_width(segment))


func _add_corner_verges(junction: RoadJunction) -> void:
	for number: int in junction.corners.size():
		var corner: PackedVector3Array = junction.corners[number]
		if corner.size() < 2:
			continue
		var walks: Vector2 = junction.corner_sidewalks[number]
		var widths: PackedFloat32Array = []
		for index: int in corner.size():
			widths.append(lerpf(walks.x, walks.y, index / (corner.size() - 1.0)))
		_add_verge(corner, RoadLayer.corner_directions(corner), widths, RoadLayer.ROAD_VERGE)


## Trägt die abfallende Böschung neben Fahrbahn oder Gehweg ein.
func _add_verge(
	line: PackedVector3Array, outward: PackedVector3Array, widths: PackedFloat32Array, verge: float
) -> void:
	var has_sidewalk: bool = false
	for width: float in widths:
		has_sidewalk = has_sidewalk or width > 0.0
	for step: int in line.size() - 1:
		var profile: PackedVector2Array = RoadLayer.edge_profile(widths[step], has_sidewalk, verge)
		var slope: PackedVector2Array = profile.slice(profile.size() - (2 if has_sidewalk else 3))
		_add_slope(line[step], line[step + 1], outward[step], outward[step + 1], slope)


func _add_slope(
	a: Vector3, b: Vector3, out_a: Vector3, out_b: Vector3, slope: PackedVector2Array
) -> void:
	var from: Vector2 = Vector2(a.x, a.z)
	var to: Vector2 = Vector2(b.x, b.z)
	var side: Vector2 = Vector2(out_a.x + out_b.x, out_a.z + out_b.z).normalized()
	var reach: float = slope[-1].x
	var area: Rect2 = Rect2(from, Vector2.ZERO).expand(to).expand(from + side * reach).expand(
		to + side * reach
	)
	var low: Vector2i = Vector2i(((area.position - _origin) / STEP).floor()).max(Vector2i.ZERO)
	var high: Vector2i = Vector2i(((area.end - _origin) / STEP).floor()).min(
		Vector2i(CELLS - 1, CELLS - 1)
	)
	var along: Vector2 = to - from
	var length_squared: float = maxf(along.length_squared(), 0.0001)
	for row: int in range(low.y, high.y + 1):
		for column: int in range(low.x, high.x + 1):
			var place: Vector2 = _origin + Vector2(column + 0.5, row + 0.5) * STEP
			var share: float = (place - from).dot(along) / length_squared
			# Etwas Überstand schließt Keile an der Außenseite von Kurven.
			if share < -0.15 or share > 1.15:
				continue
			var out: float = (place - from).dot(side)
			if out < 0.0 or out > reach:
				continue
			var height: float = lerpf(a.y, b.y, clampf(share, 0.0, 1.0)) + _slope_height(slope, out)
			var lift: float = height - _world.surface_height_at(place)
			var cell: int = (row * CELLS + column) * BYTES
			data[cell] = Cover.VERGE
			data[cell + 1] = maxi(data[cell + 1], clampi(roundi(lift * _LIFT_SCALE), 0, 255))


static func _slope_height(slope: PackedVector2Array, out: float) -> float:
	for index: int in range(1, slope.size()):
		if out <= slope[index].x:
			return remap(out, slope[index - 1].x, slope[index].x, slope[index - 1].y, slope[index].y)
	return slope[-1].y
