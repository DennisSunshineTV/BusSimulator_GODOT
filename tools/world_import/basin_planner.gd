class_name BasinPlanner
extends RefCounted
## Stehende Gewässer aus OSM: unterscheidet Teiche, Klärbecken und Rückhaltebecken und zeichnet ihre
## Ufer. Das Gelände formt [BasinDigger].

## Abstand, den Höfe und Gärten halten.
const GAP: float = 1.6
const _TANK_USES: PackedStringArray = ["wastewater", "reservoir"]
const _DRY_USES: PackedStringArray = ["detention", "infiltration"]
const _FLOWING: PackedStringArray = ["river", "stream", "canal", "ditch"]
const _SMALLEST: float = 25.0

var basins: Array[BasinData] = []

var _ground: GroundBuilder
var _raster: Raster
var _noise: FastNoiseLite = FastNoiseLite.new()


func _init(ground: GroundBuilder) -> void:
	_ground = ground
	_raster = ground.raster
	_noise.seed = 31
	_noise.frequency = 1.0 / 11.0


## Art nach [enum BasinData.Kind] oder -1, wenn die Fläche kein stehendes Gewässer ist.
static func kind_of(area: OsmExtract.Area) -> int:
	const LEAST_ROUNDNESS: float = 0.55
	if area.tag("natural") != "water" and area.tag("landuse") not in ["basin", "reservoir"]:
		return -1
	if area.tag("water") in _FLOWING:
		return -1
	if area.tag("water") in _TANK_USES and _roundness(area.outer) > LEAST_ROUNDNESS:
		return BasinData.Kind.TANK
	if area.tag("intermittent") == "yes" or area.tag("basin") in _DRY_USES:
		return BasinData.Kind.HOLLOW
	return BasinData.Kind.POND


## 1 für einen Kreis, weniger für alles Längliche.
static func _roundness(outline: PackedVector2Array) -> float:
	var rim: float = 0.0
	for index: int in outline.size():
		rim += outline[index - 1].distance_to(outline[index])
	return 4.0 * PI * Polygons.area(outline) / (rim * rim)


## Nimmt alle Gewässer auf. Teiche sparen Straßen, Wege und Häuser aus.
func collect(
	areas: Array[OsmExtract.Area], bounds: Rect2, segments: Array[RoadSegment], buildings: Array[BuildingData]
) -> void:
	for area: OsmExtract.Area in areas:
		var kind: int = kind_of(area)
		if kind < 0 or Polygons.area(area.outer) < _SMALLEST or not bounds.has_point(area.outer[0]):
			continue
		if kind == BasinData.Kind.TANK:
			_add(kind, _walled(area.outer))
			continue
		var parts: Array[PackedVector2Array] = [area.outer]
		if kind == BasinData.Kind.POND:
			for obstacle: PackedVector2Array in _obstacles_in(area.outer, segments, buildings):
				var rest: Array[PackedVector2Array] = []
				for part: PackedVector2Array in parts:
					rest.append_array(Polygons.clip(part, obstacle))
				parts = rest
		for part: PackedVector2Array in parts:
			for wide: PackedVector2Array in _without_necks(part):
				if Polygons.area(wide) >= _SMALLEST:
					_add(kind, _shoreline(wide))


## Engstellen fallen weg: Dort kreuzten sich die gerundeten Ufer.
static func _without_necks(outline: PackedVector2Array) -> Array[PackedVector2Array]:
	const HALF_WIDTH: float = 1.4
	var result: Array[PackedVector2Array] = []
	for core: PackedVector2Array in Polygons.offset(outline, -HALF_WIDTH):
		result.append_array(Polygons.offset(core, HALF_WIDTH))
	return result


func _add(kind: int, outline: PackedVector2Array) -> void:
	var basin: BasinData = BasinData.new()
	basin.kind = kind as BasinData.Kind
	basin.outline = outline
	if not Polygons.is_clockwise(outline):
		basin.outline.reverse()
	basin.update_bounds()
	basins.append(basin)


## Fahrbahnen, Wege und Grundrisse samt etwas Ufer davor, die in die Fläche ragen.
static func _obstacles_in(
	outline: PackedVector2Array, segments: Array[RoadSegment], buildings: Array[BuildingData]
) -> Array[PackedVector2Array]:
	const ROAD_BANK: float = 2.6
	const PATH_BANK: float = 1.6
	const HOUSE_BANK: float = 1.6
	const CHUNK: int = 8
	var result: Array[PackedVector2Array] = []
	var area: Rect2 = RoadCorridors.bounds_of(outline)
	for segment: RoadSegment in segments:
		var reach: Rect2 = Rect2(segment.points[0].x, segment.points[0].z, 0.0, 0.0)
		for point: Vector3 in segment.points:
			reach = reach.expand(Vector2(point.x, point.z))
		if segment.bridge or segment.tunnel or not reach.grow(9.0).intersects(area):
			continue
		var geometry: RoadGeometry = RoadGeometry.create(segment)
		var bank: float = ROAD_BANK if segment.is_drivable() else PATH_BANK
		var last: int = geometry.points.size() - 1
		for from: int in range(0, last, CHUNK):
			result.append(RoadCorridors.of_road(geometry, from, mini(from + CHUNK, last), bank))
	for building: BuildingData in buildings:
		if RoadCorridors.bounds_of(building.footprint).intersects(area):
			result.append_array(Polygons.offset(building.footprint, HOUSE_BANK))
	return result


## Fast runde Umrisse werden zum Kreis.
static func _walled(outline: PackedVector2Array) -> PackedVector2Array:
	const ROUND: float = 0.93
	const EDGE: float = 1.4
	if _roundness(outline) < ROUND:
		return outline
	var middle: Vector2 = Vector2.ZERO
	for point: Vector2 in outline:
		middle += point / outline.size()
	var radius: float = sqrt(Polygons.area(outline) / PI)
	var count: int = maxi(20, roundi(TAU * radius / EDGE))
	var result: PackedVector2Array = []
	for number: int in count:
		result.append(middle + Vector2.from_angle(TAU * number / count) * radius)
	return result


## Rundet den eckigen Umriss der Karte und setzt alle zwei Meter einen Punkt.
func _shoreline(outline: PackedVector2Array) -> PackedVector2Array:
	const PASSES: int = 2
	const SPACING: float = 2.0
	const FEWEST: int = 12
	var curve: PackedVector2Array = outline
	for _pass: int in PASSES:
		var cut: PackedVector2Array = []
		for index: int in curve.size():
			cut.append(curve[index - 1].lerp(curve[index], 0.25))
			cut.append(curve[index - 1].lerp(curve[index], 0.75))
		curve = cut
	var length: float = 0.0
	for index: int in curve.size():
		length += curve[index - 1].distance_to(curve[index])
	var step: float = length / maxi(FEWEST, roundi(length / SPACING))
	var wobble: float = minf(sqrt(Polygons.area(outline)) * 0.03, 0.55)
	var result: PackedVector2Array = []
	var next: float = 0.0
	var travelled: float = 0.0
	for index: int in curve.size():
		var from: Vector2 = curve[index - 1]
		var part: float = from.distance_to(curve[index])
		while next < travelled + part - 0.001 and next < length - step * 0.5:
			var place: Vector2 = from.lerp(curve[index], (next - travelled) / part)
			var out: Vector2 = (curve[index] - from).orthogonal().normalized()
			result.append(place + out * _noise.get_noise_2dv(place) * wobble * 2.0)
			next += step
		travelled += part
	return result


## Hält Bewuchs aus dem Wasser und zeigt Becken auf der Karte.
func mark() -> void:
	const TANK_INSET: float = 1.8
	for basin: BasinData in basins:
		if basin.kind == BasinData.Kind.HOLLOW:
			continue
		var rim: float = BasinDigger.TANK_RIM if basin.kind == BasinData.Kind.TANK else 0.0
		for grown: PackedVector2Array in Polygons.offset(basin.outline, rim):
			for cell: int in _raster.cells_in(grown):
				_ground.ground[cell] |= WorldData.OCCUPIED_BIT
		if basin.kind == BasinData.Kind.TANK:
			for inner: PackedVector2Array in Polygons.offset(basin.outline, -TANK_INSET):
				_raster.fill_polygon(
					_ground.ground, inner, [], WorldTypes.Ground.WATER | WorldData.OCCUPIED_BIT
				)
