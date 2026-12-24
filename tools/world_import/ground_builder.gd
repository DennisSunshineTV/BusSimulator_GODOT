class_name GroundBuilder
extends RefCounted
## Bodenarten und Geländehöhen im Weltraster, angepasst an Straßen und Gewässer.

## Gelände liegt unter der Fahrbahn, damit es nie durch die Straßendecke stößt.
const _ROAD_BED_DEPTH: float = 0.25
const _CORE_MARGIN: float = 3.0
const _SLOPE_WIDTH: float = 12.0
const _CORE_WEIGHT: float = 1000.0
const _BRIDGE_CLEARANCE: float = 0.5
const _STREAM_DEPTH: float = 0.9
## Später Genanntes überdeckt Früheres.
const _LAYERS: Array[Dictionary] = [
	{"landuse": ["residential", "farmyard", "cemetery", "religious", "allotments", "construction"],
		"amenity": ["school", "kindergarten", "hospital", "nursing_home"]},
	{"landuse": ["farmland"]},
	{"landuse": ["meadow", "orchard", "vineyard", "greenfield"], "natural": ["grassland", "heath"]},
	{"landuse": ["industrial", "commercial", "retail", "railway", "landfill"]},
	{"landuse": ["forest"], "natural": ["wood", "scrub"]},
	{"landuse": ["grass", "village_green", "recreation_ground"],
		"leisure": ["park", "pitch", "playground", "garden", "golf_course"]},
	{"landuse": ["quarry"], "natural": ["bare_rock", "scree"]},
	{"natural": ["water"], "waterway": ["riverbank"], "landuse": ["basin", "reservoir"]},
]
const _BUILT_UP: PackedStringArray = [
	"residential", "commercial", "retail", "industrial", "farmyard", "cemetery", "religious"
]
const _COMMERCIAL: PackedStringArray = ["industrial", "commercial", "retail", "railway", "landfill"]

var raster: Raster
var ground: PackedByteArray = []
var heights: PackedFloat32Array = []

var _built_up: PackedByteArray = []
var _commercial: PackedByteArray = []
## Wie stark das Gelände an Straßen angeglichen ist; 1 im Straßenbereich.
var _graded: PackedFloat32Array = []


func _init(area: Rect2, step: float) -> void:
	raster = Raster.new(area, step)
	ground.resize(raster.cell_count())
	_built_up.resize(raster.cell_count())
	_commercial.resize(raster.cell_count())
	heights.resize(raster.cell_count())


func paint_areas(areas: Array[OsmExtract.Area]) -> void:
	for layer: Dictionary in _LAYERS:
		for area: OsmExtract.Area in areas:
			if not _matches(area, layer):
				continue
			raster.fill_polygon(ground, area.outer, area.holes, _ground_of(area))
			if area.tag("landuse") in _BUILT_UP:
				raster.fill_polygon(_built_up, area.outer, area.holes, 1)
			if area.tag("landuse") in _COMMERCIAL:
				raster.fill_polygon(_commercial, area.outer, area.holes, 1)


func is_built_up(position: Vector2) -> bool:
	return _built_up[_cell_at(position)] == 1


## Ob die Stelle in einem Gewerbegebiet liegt.
func is_commercial(position: Vector2) -> bool:
	return _commercial[_cell_at(position)] == 1


func _cell_at(position: Vector2) -> int:
	var cell: Vector2i = Vector2i(((position - raster.origin) / raster.step).round())
	cell = cell.clamp(Vector2i.ZERO, raster.size - Vector2i.ONE)
	return cell.y * raster.size.x + cell.x


func sample_elevation(elevation: ElevationModel) -> void:
	var task: int = WorkerThreadPool.add_group_task(
		_sample_row.bind(elevation, heights), raster.size.y
	)
	WorkerThreadPool.wait_for_group_task_completion(task)


## Formt Dämme und Einschnitte: im Straßenbereich genau, daneben auslaufend.
func grade_roads(segments: Array[RoadSegment], junctions: Array[RoadJunction]) -> void:
	var weights: PackedFloat32Array = []
	var sums: PackedFloat32Array = []
	var blends: PackedFloat32Array = []
	for list: PackedFloat32Array in [weights, sums, blends] as Array[PackedFloat32Array]:
		list.resize(raster.cell_count())
	for segment: RoadSegment in segments:
		if segment.bridge:
			continue
		var core: float = segment.width * 0.5
		if segment.is_drivable():
			core += maxf(segment.sidewalk_left, segment.sidewalk_right) + _CORE_MARGIN
		else:
			core += 1.0
		var reach: float = core + (_SLOPE_WIDTH if segment.is_drivable() else 5.0)
		for index: int in range(1, segment.points.size()):
			_grade_line(
				segment.points[index - 1], segment.points[index], core, reach, weights, sums, blends
			)
	for junction: RoadJunction in junctions:
		for point: Vector3 in junction.outline:
			_grade_line(junction.center, point, 4.5, 14.0, weights, sums, blends)
	for cell: int in heights.size():
		if weights[cell] > 0.0:
			var target: float = sums[cell] / weights[cell] - _ROAD_BED_DEPTH
			heights[cell] = lerpf(heights[cell], target, blends[cell])
	_graded = blends
	_uncover_roads(segments)


## Neben Brücken treffen hohe Dämme auf tiefer liegende Straßen. Die untere
## Straße bleibt in jedem Fall frei, ebenso die Brückenfahrbahn an den Widerlagern.
## Wege folgen danach, dürfen aber keinen Straßendamm angraben.
func _uncover_roads(segments: Array[RoadSegment]) -> void:
	var is_roadbed: PackedByteArray = []
	is_roadbed.resize(heights.size())
	for segment: RoadSegment in segments:
		if segment.is_drivable():
			_uncover(segment, is_roadbed, true)
	for segment: RoadSegment in segments:
		if not segment.is_drivable():
			_uncover(segment, is_roadbed, false)


func _uncover(segment: RoadSegment, is_roadbed: PackedByteArray, claims: bool) -> void:
	# Auch die Rasterpunkte erfassen, zwischen denen der Fahrbahnrand interpoliert.
	var reach: float = segment.width * 0.5 + raster.step * 1.5
	var depth: float = _BRIDGE_CLEARANCE if segment.bridge else _ROAD_BED_DEPTH * 0.6
	for index: int in range(1, segment.points.size()):
		var a: Vector3 = segment.points[index - 1]
		var b: Vector3 = segment.points[index]
		raster.visit_near_line(
			Vector2(a.x, a.z), Vector2(b.x, b.z), reach,
			func(cell: int, distance: float, along: float) -> void:
				if claims:
					if distance < segment.width * 0.5 + 1.0:
						is_roadbed[cell] = 1
				elif is_roadbed[cell] != 0:
					return
				heights[cell] = minf(heights[cell], lerpf(a.y, b.y, along) - depth)
		)


func carve_streams(streams: Array[LinearFeature]) -> void:
	var depths: PackedFloat32Array = []
	depths.resize(heights.size())
	for stream: LinearFeature in streams:
		var half: float = stream.width * 0.5
		for index: int in range(1, stream.points.size()):
			var a: Vector3 = stream.points[index - 1]
			var b: Vector3 = stream.points[index]
			raster.visit_near_line(
				Vector2(a.x, a.z), Vector2(b.x, b.z), half + 6.0,
				func(cell: int, distance: float, _along: float) -> void:
					var depth: float = _STREAM_DEPTH * (1.0 - smoothstep(half, half + 6.0, distance))
					depths[cell] = maxf(depths[cell], depth)
			)
	for cell: int in heights.size():
		if ground[cell] & WorldData.OCCUPIED_BIT == 0:
			heights[cell] -= depths[cell]


func mark_roads(segments: Array[RoadSegment], junctions: Array[RoadJunction]) -> void:
	for segment: RoadSegment in segments:
		var reach: float = segment.width * 0.5 + 0.5
		if segment.is_drivable():
			reach += maxf(segment.sidewalk_left, segment.sidewalk_right) + 0.7
		for index: int in range(1, segment.points.size()):
			_mark_line(segment.points[index - 1], segment.points[index], reach)
	for junction: RoadJunction in junctions:
		for point: Vector3 in junction.outline:
			_mark_line(junction.center, point, 2.5)


## Ob ein Rasterpunkt ganz an eine Straße angeglichen ist und deshalb fest bleibt.
func is_road_level(cell: int) -> bool:
	return _graded[cell] >= 0.999


## Höfe tragen keinen Bewuchs. Ihr Rand bleibt grün, weil die Decke selbst ihn genauer zeichnet
## als das grobe Raster.
func mark_yards(yards: Array[YardData]) -> void:
	const RIM: float = 1.0
	const CORE: float = 2.6
	for yard: YardData in yards:
		for grown: PackedVector2Array in Geometry2D.offset_polygon(yard.outline, RIM):
			for cell: int in raster.cells_in(grown):
				var kind: int = ground[cell] & ~WorldData.OCCUPIED_BIT
				if kind in [WorldTypes.Ground.FIELD_CROP, WorldTypes.Ground.FOREST, WorldTypes.Ground.ROCK]:
					kind = WorldTypes.Ground.LAWN
				ground[cell] = kind | WorldData.OCCUPIED_BIT
		var is_loose: bool = yard.surface in [WorldTypes.Surface.GRAVEL, WorldTypes.Surface.DIRT]
		var paved: WorldTypes.Ground = WorldTypes.Ground.GRAVEL if is_loose else WorldTypes.Ground.PAVED
		for core: PackedVector2Array in Geometry2D.offset_polygon(yard.outline, -CORE):
			raster.fill_polygon(ground, core, [], paved | WorldData.OCCUPIED_BIT)


func mark_buildings(buildings: Array[BuildingData]) -> void:
	for building: BuildingData in buildings:
		var count: int = building.footprint.size()
		for index: int in count:
			var a: Vector2 = building.footprint[index]
			var b: Vector2 = building.footprint[(index + 1) % count]
			_mark_line(Vector3(a.x, 0.0, a.y), Vector3(b.x, 0.0, b.y), 2.5)
		_mark_inside(building.footprint)


## Auch die Fläche innerhalb großer Gebäude bleibt frei von Bewuchs.
func _mark_inside(footprint: PackedVector2Array) -> void:
	var bounds: Rect2 = Rect2(footprint[0], Vector2.ZERO)
	for point: Vector2 in footprint:
		bounds = bounds.expand(point)
	var low: Vector2i = Vector2i(((bounds.position - raster.origin) / raster.step).floor())
	var high: Vector2i = Vector2i(((bounds.end - raster.origin) / raster.step).ceil())
	for row: int in range(maxi(low.y, 0), mini(high.y, raster.size.y - 1) + 1):
		for column: int in range(maxi(low.x, 0), mini(high.x, raster.size.x - 1) + 1):
			if Geometry2D.is_point_in_polygon(raster.position_of(column, row), footprint):
				ground[row * raster.size.x + column] |= WorldData.OCCUPIED_BIT


func height_at(position: Vector2) -> float:
	var local: Vector2 = (position - raster.origin) / raster.step
	var column: int = clampi(floori(local.x), 0, raster.size.x - 2)
	var row: int = clampi(floori(local.y), 0, raster.size.y - 2)
	var cell: int = row * raster.size.x + column
	var x: float = clampf(local.x - column, 0.0, 1.0)
	return lerpf(
		lerpf(heights[cell], heights[cell + 1], x),
		lerpf(heights[cell + raster.size.x], heights[cell + raster.size.x + 1], x),
		clampf(local.y - row, 0.0, 1.0)
	)


static func _matches(area: OsmExtract.Area, layer: Dictionary) -> bool:
	for key: String in layer:
		if area.tag(key) in (layer[key] as Array):
			return true
	return false


static func _ground_of(area: OsmExtract.Area) -> WorldTypes.Ground:
	if area.tag("natural") == "water" or area.tag("waterway") == "riverbank":
		return WorldTypes.Ground.WATER
	if area.tag("natural") in ["wood", "scrub"]:
		return WorldTypes.Ground.FOREST
	if area.tag("natural") in ["bare_rock", "scree"]:
		return WorldTypes.Ground.ROCK
	match area.tag("landuse"):
		"farmland":
			return WorldTypes.Ground.FIELD_CROP
		"forest":
			return WorldTypes.Ground.FOREST
		"railway":
			return WorldTypes.Ground.GRAVEL
		"industrial", "commercial", "retail", "landfill":
			return WorldTypes.Ground.MEADOW
		"quarry":
			return WorldTypes.Ground.ROCK
		"basin", "reservoir":
			return WorldTypes.Ground.WATER
		"meadow", "orchard", "vineyard", "greenfield":
			return WorldTypes.Ground.MEADOW
	return WorldTypes.Ground.MEADOW if area.tag("natural") != "" else WorldTypes.Ground.LAWN


func _sample_row(row: int, elevation: ElevationModel, target: PackedFloat32Array) -> void:
	elevation.sample_row(raster.position_of(0, row), raster.step, raster.size.x, target, row)


func _grade_line(
	a: Vector3, b: Vector3, core: float, reach: float,
	weights: PackedFloat32Array, sums: PackedFloat32Array, blends: PackedFloat32Array
) -> void:
	raster.visit_near_line(
		Vector2(a.x, a.z), Vector2(b.x, b.z), reach,
		func(cell: int, distance: float, along: float) -> void:
			var blend: float = 1.0 - smoothstep(core, reach, distance)
			# Nahe Straßen dominieren, sonst zieht eine Nachbarstraße das Planum schief.
			var weight: float = _CORE_WEIGHT / (1.0 + distance * distance) if distance < core else blend
			weights[cell] += weight
			sums[cell] += weight * lerpf(a.y, b.y, along)
			blends[cell] = maxf(blends[cell], blend)
	)


func _mark_line(a: Vector3, b: Vector3, reach: float) -> void:
	raster.visit_near_line(
		Vector2(a.x, a.z), Vector2(b.x, b.z), reach,
		func(cell: int, _distance: float, _along: float) -> void:
			ground[cell] = ground[cell] | WorldData.OCCUPIED_BIT
	)


func ground_type_at(position: Vector2) -> WorldTypes.Ground:
	return (ground[_cell_at(position)] & ~WorldData.OCCUPIED_BIT) as WorldTypes.Ground
