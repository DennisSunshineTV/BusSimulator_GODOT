class_name YardPlanner
extends RefCounted
## Plant befestigte Flächen abseits der Straßen: Parkplätze aus OSM sowie Höfe rund um Hallen,
## Bauernhöfe, Kirchen und öffentliche Gebäude. Jede Fläche endet genau am Straßenrand.


## Fläche vor dem Zuschnitt.
class Site:
	extends RefCounted
	var kind: WorldTypes.YardKind
	var surface: WorldTypes.Surface
	var outline: PackedVector2Array
	var variation: int
	## Nummern der Flächen in [member YardPlanner.yards].
	var pieces: PackedInt32Array = []


const _ESTATES: PackedStringArray = ["industrial", "commercial", "retail", "farmyard"]
const _INSTITUTIONS: PackedStringArray = [
	"school", "kindergarten", "hospital", "nursing_home", "fire_station", "townhall", "community_centre"
]
const _HIDDEN_PARKING: PackedStringArray = [
	"underground", "multi-storey", "rooftop", "garage_boxes", "carports", "sheds"
]
const _DWELLINGS: Array[WorldTypes.BuildingKind] = [
	WorldTypes.BuildingKind.HOUSE, WorldTypes.BuildingKind.APARTMENTS
]
## Abstand der Hofkante vom Gebäude je Art.
const _MARGINS: Dictionary[WorldTypes.YardKind, float] = {
	WorldTypes.YardKind.BUSINESS: 8.5, WorldTypes.YardKind.WORKS: 24.0,
	WorldTypes.YardKind.LOGISTICS: 18.0, WorldTypes.YardKind.FARM: 6.0,
	WorldTypes.YardKind.PUBLIC: 5.0,
}
## Lücken bis zur doppelten Breite wachsen zu einem Hof zusammen.
const _CLOSING: float = 3.5
## Schmalere Zipfel fallen weg.
const _SLIVER: float = 0.35
const _HAIR: float = 0.01
const _ROAD_GAP: float = 0.02
const _FENCE_CLEARANCE: float = 1.0
const _HOUSE_GAP: float = 3.5
const _BRIDGE_GAP: float = 6.0
const _SMALLEST_AREA: float = 20.0
## Kleinere Stücke bleiben nur als Restfläche zwischen Fahrgassen.
const _SMALLEST_REST: float = 1.5
## Schmale Lücken zwischen zwei Fahrgassen, in denen sonst Gras wüchse.
const _SMALLEST_GAP: float = 0.02
const _ENTRY_REACH: float = 70.0
## Straßen werden stückweise abgezogen, sonst dauert jeder Schnitt zu lange.
const _ROAD_CHUNK: int = 16

## Kennungen in [member roads].
enum Way { PATH, SERVICE, STREET }

var yards: Array[YardData] = []
var roads: PolygonIndex = PolygonIndex.new()
## Fahrbahnen mit dem Streifen daneben, in dem kein Zaun stehen darf.
var roadsides: PolygonIndex = PolygonIndex.new()
## Brücken samt ihren Böschungen.
var bridges: PolygonIndex = PolygonIndex.new()
## Kennung ist die Nummer in der Gebäudeliste.
var houses: PolygonIndex = PolygonIndex.new()
## Kennung ist die Nummer in [member yards].
var placed: PolygonIndex = PolygonIndex.new()

var _buildings: Array[BuildingData]
var _is_settled: PackedByteArray = []
var sites: Array[Site] = []


func plan(
	areas: Array[OsmExtract.Area], buildings: Array[BuildingData], segments: Array[RoadSegment],
	junctions: Array[RoadJunction]
) -> void:
	_buildings = buildings
	_is_settled.resize(buildings.size())
	_index_roads(segments, junctions)
	for number: int in buildings.size():
		houses.add(buildings[number].footprint, number)
	for area: OsmExtract.Area in areas:
		_add_mapped(area)
	for area: OsmExtract.Area in areas:
		if area.tag("landuse") in _ESTATES or area.tag("amenity") in _INSTITUTIONS:
			_add_estate(area)
	_add_lone_buildings()
	for site: Site in sites:
		_settle(site)
	for number: int in yards.size():
		_label_edges(number)


func _index_roads(segments: Array[RoadSegment], junctions: Array[RoadJunction]) -> void:
	for segment: RoadSegment in segments:
		if segment.tunnel:
			continue
		var geometry: RoadGeometry = RoadGeometry.create(segment)
		if segment.bridge:
			bridges.add(RoadCorridors.of_road(geometry, 0, geometry.points.size() - 1, _BRIDGE_GAP))
			continue
		var tag: Way = Way.PATH
		if segment.is_drivable():
			tag = Way.SERVICE if segment.road_class == WorldTypes.RoadClass.SERVICE else Way.STREET
		var last: int = geometry.points.size() - 1
		for from: int in range(0, last, _ROAD_CHUNK):
			var to: int = mini(from + _ROAD_CHUNK, last)
			roads.add(RoadCorridors.of_road(geometry, from, to, _ROAD_GAP), tag)
			if segment.is_drivable():
				roadsides.add(
					RoadCorridors.of_road(geometry, from, to, _ROAD_GAP, _FENCE_CLEARANCE)
				)
	for junction: RoadJunction in junctions:
		for outline: PackedVector2Array in RoadCorridors.of_junction(junction, _ROAD_GAP):
			roads.add(outline, Way.STREET)
		for outline: PackedVector2Array in RoadCorridors.of_junction(
			junction, _ROAD_GAP, _FENCE_CLEARANCE
		):
			roadsides.add(outline)


func _add_site(
	kind: WorldTypes.YardKind, surface: WorldTypes.Surface, outline: PackedVector2Array, variation: int
) -> void:
	var site: Site = Site.new()
	site.kind = kind
	site.surface = surface
	site.outline = _positive(outline)
	site.variation = variation
	sites.append(site)


## Parkplätze, Tankstellen und Plätze stehen mit Umriss in der Karte.
func _add_mapped(area: OsmExtract.Area) -> void:
	if area.tag("building") != "" or area.outer.size() < 3:
		return
	var variation: int = hash(area.id)
	if area.tag("amenity") == "parking":
		if area.tag("parking") in _HIDDEN_PARKING:
			return
		var is_small: bool = Polygons.area(area.outer) < 320.0
		var fallback: WorldTypes.Surface = WorldTypes.Surface.ASPHALT
		if absi(variation) % 100 < (60 if is_small else 30):
			fallback = WorldTypes.Surface.PAVING
		_add_site(WorldTypes.YardKind.PARKING, _surface_of(area, fallback), area.outer, variation)
	elif area.tag("amenity") in ["fuel", "bus_station", "car_wash"]:
		_add_site(
			WorldTypes.YardKind.BUSINESS, _surface_of(area, WorldTypes.Surface.ASPHALT), area.outer, variation
		)
	elif SportsPlanner.is_pitch(area) and SportsPlanner.surface_of(area) >= 0:
		_add_site(
			WorldTypes.YardKind.SPORTS, SportsPlanner.surface_of(area) as WorldTypes.Surface, area.outer,
			variation
		)
	elif area.tag("place") == "square" or area.tag("highway") == "pedestrian" and area.tag("area") == "yes":
		_add_site(
			WorldTypes.YardKind.SQUARE, _surface_of(area, WorldTypes.Surface.PAVING), area.outer, variation
		)


static func _surface_of(area: OsmExtract.Area, fallback: WorldTypes.Surface) -> WorldTypes.Surface:
	match area.tag("surface"):
		"asphalt", "paved":
			return WorldTypes.Surface.ASPHALT
		"paving_stones", "concrete:plates":
			return WorldTypes.Surface.PAVING
		"cobblestone", "sett", "unhewn_cobblestone":
			return WorldTypes.Surface.COBBLE
		"concrete":
			return WorldTypes.Surface.CONCRETE
		"gravel", "fine_gravel", "compacted", "unpaved", "pebblestone", "ground", "dirt", "grass":
			return WorldTypes.Surface.GRAVEL
	return fallback


## Gewerbegebiet, Bauernhof oder Schule: Höfe rund um alle Gebäude des Geländes.
func _add_estate(area: OsmExtract.Area) -> void:
	var members: Array[BuildingData] = []
	var covered: float = 0.0
	var largest: float = 0.0
	for number: int in houses.near(RoadCorridors.bounds_of(area.outer)):
		var building: BuildingData = _buildings[number]
		if _is_settled[number] == 1 or building.kind in _DWELLINGS:
			continue
		if not Geometry2D.is_point_in_polygon(houses.bounds[number].get_center(), area.outer):
			continue
		_is_settled[number] = 1
		var surface: float = Polygons.area(building.footprint)
		covered += surface
		largest = maxf(largest, surface)
		if surface > 20.0:
			members.append(building)
	if members.is_empty():
		return
	var total: float = Polygons.area(area.outer)
	var kind: WorldTypes.YardKind = WorldTypes.YardKind.BUSINESS
	if area.tag("landuse") == "farmyard":
		kind = WorldTypes.YardKind.FARM
	elif area.tag("landuse") not in _ESTATES:
		kind = WorldTypes.YardKind.PUBLIC
	elif covered < total * 0.1 and total > 30000.0:
		kind = WorldTypes.YardKind.WORKS
	elif largest > 3000.0:
		kind = WorldTypes.YardKind.LOGISTICS
	var limits: Array[PackedVector2Array] = Geometry2D.offset_polygon(area.outer, -1.2)
	for outline: PackedVector2Array in _around(members, _MARGINS[kind]):
		for limit: PackedVector2Array in limits:
			for part: PackedVector2Array in _outers(Geometry2D.intersect_polygons(outline, limit)):
				_add_site(kind, _surface_for(kind, area.id), part, hash(area.id))


## Hallen, Schulen und Kirchen außerhalb solcher Gebiete.
func _add_lone_buildings() -> void:
	for number: int in _buildings.size():
		var building: BuildingData = _buildings[number]
		if _is_settled[number] == 1:
			continue
		var kind: WorldTypes.YardKind = WorldTypes.YardKind.PUBLIC
		match building.kind:
			WorldTypes.BuildingKind.INDUSTRIAL:
				kind = WorldTypes.YardKind.BUSINESS
			WorldTypes.BuildingKind.PUBLIC, WorldTypes.BuildingKind.CHURCH:
				pass
			_:
				continue
		if Polygons.area(building.footprint) < 90.0:
			continue
		for outline: PackedVector2Array in _around([building], _MARGINS[kind]):
			_add_site(kind, _surface_for(kind, building.variation), outline, building.variation)


static func _surface_for(kind: WorldTypes.YardKind, seed_value: int) -> WorldTypes.Surface:
	var choice: int = absi(hash(seed_value * 31)) % 100
	match kind:
		WorldTypes.YardKind.FARM:
			if choice < 30:
				return WorldTypes.Surface.COBBLE
			return WorldTypes.Surface.CONCRETE if choice < 65 else WorldTypes.Surface.ASPHALT
		WorldTypes.YardKind.PUBLIC:
			return WorldTypes.Surface.COBBLE if choice < 25 else WorldTypes.Surface.PAVING
		WorldTypes.YardKind.WORKS:
			return WorldTypes.Surface.CONCRETE if choice < 35 else WorldTypes.Surface.ASPHALT
	return WorldTypes.Surface.PAVING if choice < 30 else WorldTypes.Surface.ASPHALT


## Vereinigte Umgebung mehrerer Gebäude; Innenhöfe zählen mit.
static func _around(members: Array[BuildingData], margin: float) -> Array[PackedVector2Array]:
	var merged: Array[PackedVector2Array] = []
	for building: BuildingData in members:
		for grown: PackedVector2Array in Geometry2D.offset_polygon(
			building.footprint, margin + _CLOSING, Geometry2D.JOIN_MITER
		):
			var current: PackedVector2Array = _positive(grown)
			var rest: Array[PackedVector2Array] = []
			for other: PackedVector2Array in merged:
				var joined: Array[PackedVector2Array] = _outers(Geometry2D.merge_polygons(current, other))
				if joined.size() == 1:
					current = joined[0]
				else:
					rest.append(other)
			rest.append(current)
			merged = rest
	var result: Array[PackedVector2Array] = []
	for outline: PackedVector2Array in merged:
		result.append_array(_outers(
			Geometry2D.offset_polygon(outline, -_CLOSING, Geometry2D.JOIN_MITER)
		))
	return result


## Umlaufsinn, in dem [Geometry2D] äußere Umrisse liefert.
static func _positive(outline: PackedVector2Array) -> PackedVector2Array:
	var result: PackedVector2Array = outline.duplicate()
	if Polygons.is_clockwise(result):
		result.reverse()
	return result


## Umrisse ohne die Löcher.
static func _outers(parts: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	return parts.filter(
		func(part: PackedVector2Array) -> bool: return not Polygons.is_clockwise(part)
	)


## Schneidet eine Fläche zu und nimmt die übrigen Stücke auf.
func _settle(site: Site) -> void:
	var parts: Array[PackedVector2Array] = [site.outline]
	if site.kind not in [WorldTypes.YardKind.SQUARE, WorldTypes.YardKind.SPORTS]:
		parts = _with_entry(site)
	var area: Rect2 = RoadCorridors.bounds_of(parts[0])
	for number: int in roads.near(area):
		parts = _without(parts, roads.outlines[number])
	for number: int in bridges.near(area):
		parts = _without(parts, bridges.outlines[number])
	for number: int in houses.near(area.grow(_HOUSE_GAP)):
		if _buildings[houses.tags[number]].kind not in _DWELLINGS:
			continue
		for grown: PackedVector2Array in Geometry2D.offset_polygon(houses.outlines[number], _HOUSE_GAP):
			parts = _without(parts, grown)
	for number: int in placed.near(area):
		parts = _without(parts, placed.outlines[number])
	for part: PackedVector2Array in parts:
		var rests: Array[PackedVector2Array] = [part]
		for outline: PackedVector2Array in _opened(part, _SLIVER):
			_store(site, outline, _SMALLEST_REST)
			rests = _without(rests, outline)
		for rest: PackedVector2Array in rests:
			for outline: PackedVector2Array in _opened(rest, _HAIR):
				_store(site, outline, _SMALLEST_GAP)


## Stücke ohne Ausläufer, die schmaler als das Doppelte von [param reach] sind.
static func _opened(part: PackedVector2Array, reach: float) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for core: PackedVector2Array in _outers(
		Geometry2D.offset_polygon(part, -reach, Geometry2D.JOIN_MITER)
	):
		result.append_array(_outers(Geometry2D.offset_polygon(core, reach, Geometry2D.JOIN_MITER)))
	return result


func _store(site: Site, outline: PackedVector2Array, least: float) -> void:
	var tidy: PackedVector2Array = _tidied(outline)
	if tidy.size() < 3 or Polygons.triangulate(tidy).is_empty():
		return
	if not Polygons.is_clockwise(tidy):
		tidy.reverse()
	var surface: float = Polygons.area(tidy)
	if surface < least or surface < _SMALLEST_AREA and not _is_enclosed(tidy):
		return
	var yard: YardData = YardData.new()
	yard.kind = site.kind
	yard.surface = site.surface
	yard.outline = tidy
	yard.variation = hash([site.variation, yards.size()])
	site.pieces.append(yards.size())
	placed.add(tidy, yards.size())
	yards.append(yard)


## Ob eine Fläche ringsum an Fahrbahnen, Höfe oder Gebäude grenzt.
func _is_enclosed(outline: PackedVector2Array) -> bool:
	const SPACING: float = 0.5
	const PROBE: float = 0.35
	var open: int = 0
	var total: int = 0
	for index: int in outline.size():
		var a: Vector2 = outline[index - 1]
		var b: Vector2 = outline[index]
		var out: Vector2 = -(b - a).orthogonal().normalized() * PROBE
		for step: int in maxi(1, roundi(a.distance_to(b) / SPACING)):
			total += 1
			if _neighbour_at(a.move_toward(b, (step + 0.5) * SPACING) + out, -1) == YardData.Edge.FREE:
				open += 1
	return open < total * 0.2


## Entfernt fast doppelte Punkte und solche auf gerader Strecke. Auch über viele Punkte hinweg
## weicht der Umriss nie weiter als die Toleranz ab.
static func _tidied(outline: PackedVector2Array) -> PackedVector2Array:
	const TOLERANCE: float = 0.015
	var result: PackedVector2Array = []
	var skipped: PackedVector2Array = []
	var count: int = outline.size()
	for index: int in count:
		var before: Vector2 = result[-1] if not result.is_empty() else outline[index - 1]
		var here: Vector2 = outline[index]
		if here.distance_to(before) < 0.08:
			continue
		skipped.append(here)
		var along: Vector2 = (outline[(index + 1) % count] - before).normalized()
		for point: Vector2 in skipped:
			if absf((point - before).cross(along)) > TOLERANCE:
				result.append(here)
				skipped.clear()
				break
	return result


## Zieht [param cut] von allen Stücken ab. Entstünde ein Loch, wird das Stück vorher geteilt.
static func _without(
	parts: Array[PackedVector2Array], cut: PackedVector2Array
) -> Array[PackedVector2Array]:
	const LEAST_HOLE: float = 0.5
	var result: Array[PackedVector2Array] = []
	var open: Array[PackedVector2Array] = parts.duplicate()
	while not open.is_empty():
		var part: PackedVector2Array = open.pop_back()
		var pieces: Array[PackedVector2Array] = Geometry2D.clip_polygons(part, cut)
		var center: float = NAN
		for piece: PackedVector2Array in pieces:
			if Polygons.is_clockwise(piece) and Polygons.area(piece) > LEAST_HOLE:
				center = RoadCorridors.bounds_of(piece).get_center().x
		if is_nan(center):
			result.append_array(_outers(pieces))
		else:
			open.append_array(_halved(part, center))
	return result


static func _halved(outline: PackedVector2Array, x: float) -> Array[PackedVector2Array]:
	var box: Rect2 = RoadCorridors.bounds_of(outline).grow(1.0)
	var result: Array[PackedVector2Array] = []
	for side: Vector2 in [Vector2(box.position.x, x), Vector2(x, box.end.x)] as Array[Vector2]:
		var half: PackedVector2Array = [
			Vector2(side.x, box.position.y), Vector2(side.y, box.position.y),
			Vector2(side.y, box.end.y), Vector2(side.x, box.end.y)
		]
		result.append_array(_outers(Geometry2D.intersect_polygons(outline, half)))
	return result


## Verbindet eine abseits gelegene Fläche mit der nächsten erreichbaren Straße.
func _with_entry(site: Site) -> Array[PackedVector2Array]:
	const TOUCHING: float = 0.4
	var result: Array[PackedVector2Array] = [site.outline]
	var is_foot: bool = site.kind == WorldTypes.YardKind.PUBLIC
	var best: float = _ENTRY_REACH
	var from: Vector2 = Vector2.ZERO
	var to: Vector2 = Vector2.ZERO
	for number: int in roads.near(RoadCorridors.bounds_of(site.outline).grow(_ENTRY_REACH)):
		if roads.tags[number] == Way.PATH and not is_foot:
			continue
		var pair: PackedVector2Array = PlotPlanner.closest_points(site.outline, roads.outlines[number])
		var distance: float = pair[0].distance_to(pair[1])
		if (
			distance < TOUCHING
			or not Geometry2D.intersect_polygons(site.outline, roads.outlines[number]).is_empty()
		):
			return result
		if distance < best and _is_open_way(pair[0], pair[1]):
			best = distance
			from = pair[0]
			to = pair[1]
	if best == _ENTRY_REACH:
		return result
	var ahead: Vector2 = (to - from).normalized()
	var side: Vector2 = ahead.orthogonal() * (1.4 if is_foot else 3.3)
	var start: Vector2 = from - ahead * 4.0
	var end: Vector2 = to + ahead * 0.8
	return _outers(Geometry2D.merge_polygons(
		site.outline, PackedVector2Array([start - side, start + side, end + side, end - side])
	))


func _is_open_way(from: Vector2, to: Vector2) -> bool:
	var steps: int = ceili(from.distance_to(to) / 1.5)
	for step: int in range(1, steps):
		if houses.has(from.lerp(to, step / float(steps))):
			return false
	return true


## Unterteilt den Umriss so, dass jede Kante genau eine Art von Nachbarn hat.
func _label_edges(number: int) -> void:
	const STEP: float = 2.0
	const PROBE: float = 0.35
	var yard: YardData = yards[number]
	var points: PackedVector2Array = []
	var edges: PackedByteArray = []
	for index: int in yard.outline.size():
		var a: Vector2 = yard.outline[index]
		var b: Vector2 = yard.outline[(index + 1) % yard.outline.size()]
		var out: Vector2 = -(b - a).orthogonal().normalized() * PROBE
		var steps: int = maxi(1, ceili(a.distance_to(b) / STEP))
		var last: int = -1
		for step: int in steps:
			var label: YardData.Edge = _neighbour_at(a.lerp(b, (step + 0.5) / steps) + out, number)
			if label != last:
				points.append(a.lerp(b, step / float(steps)))
				edges.append(label)
				last = label
	yard.outline = points
	yard.edges = edges


func _neighbour_at(place: Vector2, yard: int) -> YardData.Edge:
	if roads.has(place):
		return YardData.Edge.ROAD
	if placed.find(place, yard) >= 0:
		return YardData.Edge.SEAM
	return YardData.Edge.WALL if houses.has(place) else YardData.Edge.FREE
