class_name GroundDetail
extends RefCounted
## Feines Raster einer Kachel: wo befestigt ist und wie hoch Bankette über dem Gelände liegen.
##
## Die Weltkarte kennt nur vier Meter große Felder. Damit Gras bis an Bordstein und Hauswand
## wächst, wird jede Kachel beim Laden aus Straßen und Grundrissen nachgezeichnet.

## Bedeutung eines Felds; 0 überlässt die Bodenart der Weltkarte.
enum Cover { OPEN, VERGE, PAVED, SHORE }

const STEP: float = 0.5
const CELLS: int = 512
## Rohwerte je Feld: Bedeutung und Höhe über dem Gelände.
const BYTES: int = 2
const _LIFT_SCALE: float = 100.0
## Ab dieser Steigung ist eine Böschung eine Mauer, wie in terrain.gdshader.
const _STEEPEST: float = 1.75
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
static func create(
	world: WorldData, index: WorldIndex, plots: PlotIndex, p_tile: Vector2i
) -> GroundDetail:
	var detail: GroundDetail = GroundDetail.new(world, p_tile)
	var parts: Dictionary[Vector3i, bool] = {}
	var junctions: Array[RoadJunction] = []
	var buildings: Array[BuildingData] = []
	var platforms: Array[StopPlatform] = []
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			var near: Vector2i = p_tile + Vector2i(x, y)
			for part: Vector3i in WorldIndex.items(index.roads, near):
				parts[part] = true
			junctions.append_array(WorldIndex.items(index.junctions, near))
			buildings.append_array(WorldIndex.items(index.buildings, near))
			platforms.append_array(WorldIndex.items(index.platforms, near))
	# Erst die Bankette, dann alles Befestigte: Es hat Vorrang.
	var level: GroundLevel = index.ground_level(p_tile)
	var tops: PackedFloat32Array = []
	tops.resize(CELLS * CELLS)
	tops.fill(-INF)
	detail._draw_heights(tops, level.faces, level.first_bank)
	var yards: Array = WorldIndex.items(index.yards, p_tile)
	for yard: YardData in yards:
		detail._draw_heights(
			tops, YardMesher.verge_faces(world, level, yard, WorldStreamer.tile_rect(p_tile).grow(4.0)), 0
		)
	detail._store_lifts(tops)
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			detail._draw_streams(index.stream_surfaces(p_tile + Vector2i(x, y)))
	for part: Vector3i in parts:
		detail._pave_road(index.geometries[part.x], part.y, part.z)
	for junction: RoadJunction in junctions:
		detail._pave_junction(junction)
	for platform: StopPlatform in platforms:
		for outline: PackedVector2Array in platform.areas(_WALK_GAP):
			detail.fill(outline, Cover.PAVED)
	for building: BuildingData in buildings:
		for outline: PackedVector2Array in Geometry2D.offset_polygon(building.footprint, _WALL_GAP):
			detail.fill(outline, Cover.PAVED)
	for plot: Plot in plots.around(p_tile):
		for patch: Plot.Patch in plot.patches:
			detail.fill(patch.corners, Cover.PAVED)
	for yard: YardData in yards:
		for outline: PackedVector2Array in Geometry2D.offset_polygon(yard.outline, _WALK_GAP):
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


func _draw_streams(streams: StreamSurfaces) -> void:
	for outline: PackedVector2Array in streams.shores:
		fill(outline, Cover.SHORE)
	for outline: PackedVector2Array in streams.beds:
		fill(outline, Cover.PAVED)


func _pave_road(geometry: RoadGeometry, from: int, to: int) -> void:
	var left: float = -geometry.segment.sidewalk_left - _WALK_GAP
	var right: float = geometry.segment.sidewalk_right + _WALK_GAP
	for step: int in range(from, to):
		var outline: PackedVector2Array = []
		for corner: Vector2 in [
			Vector2(step, left), Vector2(step, right), Vector2(step + 1, right), Vector2(step + 1, left)
		] as Array[Vector2]:
			var at: int = int(corner.x)
			var side: float = corner.y + geometry.halves[at] * signf(corner.y)
			var place: Vector3 = geometry.points[at] + geometry.sides[at] * side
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
		var outward: PackedVector3Array = RoadEdge.corner_directions(corner)
		var widths: PackedFloat32Array = RoadEdge.corner_widths(corner, walks)
		for step: int in corner.size() - 1:
			var strip: PackedVector2Array = []
			for index: int in [step, step + 1] as Array[int]:
				strip.append(Vector2(corner[index].x, corner[index].z))
			for index: int in [step + 1, step] as Array[int]:
				var place: Vector3 = corner[index] + outward[index] * (widths[index] + _WALK_GAP)
				strip.append(Vector2(place.x, place.z))
			fill(strip, Cover.PAVED)


## Überträgt die Höhe der sichtbaren Straßenränder. Gehwege zählen mit, weil der Shader
## zwischen den Feldern mittelt.
func _store_lifts(tops: PackedFloat32Array) -> void:
	for cell: int in tops.size():
		if tops[cell] == -INF:
			continue
		var place: Vector2 = _origin + Vector2(
			cell % CELLS + 0.5, floori(cell / float(CELLS)) + 0.5
		) * STEP
		var lift: float = tops[cell] - _world.surface_height_at(place)
		data[cell * BYTES + 1] = clampi(roundi(lift * _LIFT_SCALE), 0, 255)


## Zeichnet Dreiecke in das Raster, jeweils die höchste Fläche gewinnt. Ab [param first_bank]
## sind es bewachsene Böschungen.
func _draw_heights(
	tops: PackedFloat32Array, faces: PackedVector3Array, first_bank: int
) -> void:
	for index: int in range(0, faces.size(), 3):
		# Eckpunkte in Feldern; y ist die Höhe.
		var a: Vector3 = _in_cells(faces[index])
		var b: Vector3 = _in_cells(faces[index + 1])
		var c: Vector3 = _in_cells(faces[index + 2])
		var first_row: int = maxi(0, ceili(minf(a.z, minf(b.z, c.z))))
		var last_row: int = mini(CELLS - 1, floori(maxf(a.z, maxf(b.z, c.z))))
		if first_row > last_row or maxf(a.x, maxf(b.x, c.x)) < 0.0 or minf(a.x, minf(b.x, c.x)) > CELLS:
			continue
		var area: float = (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
		if absf(area) < 0.001:
			continue
		var slope_x: float = ((b.y - a.y) * (c.z - a.z) - (c.y - a.y) * (b.z - a.z)) / area
		var slope_z: float = ((c.y - a.y) * (b.x - a.x) - (b.y - a.y) * (c.x - a.x)) / area
		# An Stützmauern wächst nichts.
		var is_wall: bool = Vector2(slope_x, slope_z).length() > _STEEPEST * STEP
		var cover: Cover = Cover.PAVED if is_wall else Cover.VERGE
		for row: int in range(first_row, last_row + 1):
			var left: float = INF
			var right: float = -INF
			for side: int in 3:
				var from: Vector3 = a if side == 0 else (b if side == 1 else c)
				var to: Vector3 = b if side == 0 else (c if side == 1 else a)
				if (from.z <= row) == (to.z <= row):
					continue
				var x: float = from.x + (row - from.z) / (to.z - from.z) * (to.x - from.x)
				left = minf(left, x)
				right = maxf(right, x)
			for column: int in range(maxi(0, ceili(left)), mini(CELLS - 1, floori(right)) + 1):
				var height: float = a.y + (column - a.x) * slope_x + (row - a.z) * slope_z
				var cell: int = row * CELLS + column
				if height > tops[cell]:
					tops[cell] = height
				if index >= first_bank:
					data[cell * BYTES] = cover


func _in_cells(point: Vector3) -> Vector3:
	return Vector3((point.x - _origin.x) / STEP - 0.5, point.y, (point.z - _origin.y) / STEP - 0.5)
