class_name BuildingCollector
extends RefCounted
## Liest Gebäude aus OSM und weiß, wo schon eines steht.

const _KINDS: Dictionary[String, WorldTypes.BuildingKind] = {
	"house": WorldTypes.BuildingKind.HOUSE,
	"detached": WorldTypes.BuildingKind.HOUSE,
	"semidetached_house": WorldTypes.BuildingKind.HOUSE,
	"terrace": WorldTypes.BuildingKind.HOUSE,
	"residential": WorldTypes.BuildingKind.HOUSE,
	"apartments": WorldTypes.BuildingKind.APARTMENTS,
	"garage": WorldTypes.BuildingKind.GARAGE,
	"garages": WorldTypes.BuildingKind.GARAGE,
	"carport": WorldTypes.BuildingKind.CANOPY,
	"roof": WorldTypes.BuildingKind.CANOPY,
	"barn": WorldTypes.BuildingKind.FARM,
	"farm": WorldTypes.BuildingKind.FARM,
	"farm_auxiliary": WorldTypes.BuildingKind.FARM,
	"stable": WorldTypes.BuildingKind.FARM,
	"industrial": WorldTypes.BuildingKind.INDUSTRIAL,
	"warehouse": WorldTypes.BuildingKind.INDUSTRIAL,
	"commercial": WorldTypes.BuildingKind.INDUSTRIAL,
	"retail": WorldTypes.BuildingKind.INDUSTRIAL,
	"hangar": WorldTypes.BuildingKind.INDUSTRIAL,
	"church": WorldTypes.BuildingKind.CHURCH,
	"chapel": WorldTypes.BuildingKind.CHURCH,
	"school": WorldTypes.BuildingKind.PUBLIC,
	"kindergarten": WorldTypes.BuildingKind.PUBLIC,
	"hospital": WorldTypes.BuildingKind.PUBLIC,
	"public": WorldTypes.BuildingKind.PUBLIC,
	"civic": WorldTypes.BuildingKind.PUBLIC,
	"shed": WorldTypes.BuildingKind.SHED,
	"hut": WorldTypes.BuildingKind.SHED,
	"greenhouse": WorldTypes.BuildingKind.SHED,
}

var buildings: Array[BuildingData] = []
## Außenwände; die Kennung ist die Nummer in [member buildings].
var walls: EdgeIndex = EdgeIndex.new()

var _bounds: Rect2


func _init(bounds: Rect2) -> void:
	_bounds = bounds


func collect(areas: Array[OsmExtract.Area], ground: GroundBuilder) -> void:
	for area: OsmExtract.Area in areas:
		if area.tag("building") in ["", "no", "ruins", "slurry_tank"]:
			continue
		var ring: PackedVector2Array = simplify(area.outer)
		if ring.size() < 3 or not _bounds.has_point(ring[0]):
			continue
		var surface: float = _signed_area(ring)
		if absf(surface) < 5.0:
			continue
		if surface > 0.0:
			# Bei nach Süden zeigender y-Achse bedeutet positiv: im Uhrzeigersinn.
			ring.reverse()
		ring = RoofOutline.square_footprint(ring)
		var building: BuildingData = BuildingData.new()
		building.footprint = ring
		building.name = area.tag("name")
		building.street = area.tag("addr:street")
		building.house_number = area.tag("addr:housenumber")
		building.variation = hash(area.id)
		building.kind = _kind_of(area, absf(surface), ground.is_commercial(ring[0]))
		building.levels = _levels_of(area, building)
		building.roof = _roof_of(area, building.kind, absf(surface))
		buildings.append(building)
	index_walls()


## Baut [member walls] neu auf.
func index_walls() -> void:
	walls = EdgeIndex.new()
	for number: int in buildings.size():
		var ring: PackedVector2Array = buildings[number].footprint
		for index: int in ring.size():
			walls.add(ring[index], ring[(index + 1) % ring.size()], number)


## Ersetzt ein Gebäude durch seine Teile. Die Nummern der übrigen bleiben; danach ist
## [method index_walls] nötig.
func replace(number: int, parts: Array[BuildingData]) -> void:
	buildings[number] = parts[0]
	buildings.append_array(parts.slice(1))


## Setzt die Bodenhöhen, sobald das Gelände endgültig ist.
func settle(ground: GroundBuilder) -> void:
	for building: BuildingData in buildings:
		var levels: PackedFloat32Array = _wall_levels(building.footprint, ground)
		building.ground_height = levels[0]
		if building.kind == WorldTypes.BuildingKind.INDUSTRIAL:
			# Hallentore liegen auf Hofhöhe; bergseitig steht die Halle im Hang.
			building.floor_height = levels[floori(levels.size() * 0.5)] + 0.06
		else:
			# Am Hang ragt das Haus talseitig höher heraus, statt bergseitig zu versinken.
			building.floor_height = lerpf(levels[0], levels[-1], 0.7) + 0.25


## Ob im Umkreis keine Hauswand steht.
func is_free(position: Vector2, distance: float) -> bool:
	for edge: int in walls.near(position, distance):
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
			position, walls.starts[edge], walls.ends[edge]
		)
		if closest.distance_to(position) < distance:
			return false
	return true


func covers(position: Vector2) -> bool:
	return at(position) >= 0


## Nummer des Gebäudes an einer Stelle oder −1.
func at(position: Vector2) -> int:
	const LARGEST_WALL_DISTANCE: float = 65.0
	var tested: Dictionary[int, bool] = {}
	for edge: int in walls.near(position, LARGEST_WALL_DISTANCE):
		var owner: int = walls.owners[edge]
		if tested.has(owner):
			continue
		tested[owner] = true
		if Polygons.contains(buildings[owner].footprint, position):
			return owner
	return -1


## Geländehöhen entlang der Außenwände, aufsteigend.
static func _wall_levels(footprint: PackedVector2Array, ground: GroundBuilder) -> PackedFloat32Array:
	const SPACING: float = 5.0
	var levels: PackedFloat32Array = []
	for index: int in footprint.size():
		var a: Vector2 = footprint[index - 1]
		var b: Vector2 = footprint[index]
		var steps: int = maxi(1, roundi(a.distance_to(b) / SPACING))
		for step: int in steps:
			levels.append(ground.height_at(a.lerp(b, step / float(steps))))
	levels.sort()
	return levels


static func _kind_of(
	area: OsmExtract.Area, surface: float, is_commercial: bool
) -> WorldTypes.BuildingKind:
	if area.tag("amenity") == "place_of_worship":
		return WorldTypes.BuildingKind.CHURCH
	if _KINDS.has(area.tag("building")):
		return _KINDS[area.tag("building")]
	if not area.tag("addr:housenumber").is_empty():
		if surface > 700.0 or (is_commercial and surface > 300.0):
			return WorldTypes.BuildingKind.INDUSTRIAL
		return WorldTypes.BuildingKind.HOUSE
	if surface < 24.0:
		return WorldTypes.BuildingKind.SHED
	if surface < 55.0:
		return WorldTypes.BuildingKind.GARAGE
	if is_commercial or surface > 900.0:
		return WorldTypes.BuildingKind.INDUSTRIAL
	return WorldTypes.BuildingKind.FARM


static func _levels_of(area: OsmExtract.Area, building: BuildingData) -> int:
	if area.tag("building:levels").is_valid_float():
		return clampi(roundi(area.tag("building:levels").to_float()), 1, 12)
	match building.kind:
		WorldTypes.BuildingKind.HOUSE:
			return 1 if posmod(building.variation, 10) < 4 else 2
		WorldTypes.BuildingKind.APARTMENTS:
			return 3
		WorldTypes.BuildingKind.INDUSTRIAL, WorldTypes.BuildingKind.PUBLIC:
			return 2
	return 1


static func _roof_of(
	area: OsmExtract.Area, kind: WorldTypes.BuildingKind, surface: float
) -> WorldTypes.RoofShape:
	match area.tag("roof:shape"):
		"flat": return WorldTypes.RoofShape.FLAT
		"gabled", "half-hipped", "gambrel", "saltbox": return WorldTypes.RoofShape.GABLED
		"hipped", "pyramidal", "mansard": return WorldTypes.RoofShape.HIPPED
		"skillion": return WorldTypes.RoofShape.SHED
	match kind:
		WorldTypes.BuildingKind.GARAGE, WorldTypes.BuildingKind.CANOPY:
			return WorldTypes.RoofShape.FLAT
		WorldTypes.BuildingKind.INDUSTRIAL, WorldTypes.BuildingKind.PUBLIC:
			return WorldTypes.RoofShape.FLAT if surface > 350.0 else WorldTypes.RoofShape.GABLED
		WorldTypes.BuildingKind.SHED:
			return WorldTypes.RoofShape.SHED
	return WorldTypes.RoofShape.HIPPED if posmod(hash(area.id), 9) == 0 else WorldTypes.RoofShape.GABLED


## Entfernt doppelte und auf einer Geraden liegende Eckpunkte.
static func simplify(ring: PackedVector2Array) -> PackedVector2Array:
	var result: PackedVector2Array = []
	var count: int = ring.size()
	for index: int in count:
		var previous: Vector2 = result[-1] if not result.is_empty() else ring[index - 1]
		var point: Vector2 = ring[index]
		var next: Vector2 = ring[(index + 1) % count]
		if point.distance_to(previous) < 0.15:
			continue
		if absf((point - previous).angle_to(next - point)) > 0.035:
			result.append(point)
	return result


static func _signed_area(ring: PackedVector2Array) -> float:
	var total: float = 0.0
	var previous: Vector2 = ring[-1]
	for point: Vector2 in ring:
		total += previous.cross(point)
		previous = point
	return total * 0.5
