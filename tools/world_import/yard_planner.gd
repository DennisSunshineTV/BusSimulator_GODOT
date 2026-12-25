class_name YardPlanner
extends RefCounted
## Schneidet die Flächen von [YardSiteFinder] so zu, dass jede genau am Straßenrand, am Haus oder an
## der nächsten Fläche endet.


## Schmalere Zipfel fallen weg.
const _SLIVER: float = 0.35
## Bis zur doppelten Breite und bis zu dieser Fläche schließt der Hof Zwickel zur Straße.
const _WEDGE: float = 0.8
const _LARGEST_WEDGE: float = 12.0
## Schmalere Streifen verschwinden unabhängig von ihrer Länge.
const _THIN_STRIP: float = 0.5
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
## Flächen vor dem Zuschnitt.
var sites: Array[YardSiteFinder.Site] = []
var roads: PolygonIndex = PolygonIndex.new()
## Fahrbahnen mit dem Streifen daneben, in dem kein Zaun stehen darf.
var roadsides: PolygonIndex = PolygonIndex.new()
## Brücken samt ihren Böschungen.
var bridges: PolygonIndex = PolygonIndex.new()
## Kennung ist die Nummer in der Gebäudeliste.
var houses: PolygonIndex = PolygonIndex.new()
## Kennung ist die Nummer in [member yards].
var placed: PolygonIndex = PolygonIndex.new()
## Teiche und Becken mit etwas Abstand.
var waters: PolygonIndex = PolygonIndex.new()

var _buildings: Array[BuildingData]


func plan(
	areas: Array[OsmExtract.Area], buildings: Array[BuildingData], segments: Array[RoadSegment],
	junctions: Array[RoadJunction]
) -> void:
	_buildings = buildings
	_index_roads(segments, junctions)
	for number: int in buildings.size():
		houses.add(buildings[number].footprint, number)
	sites = YardSiteFinder.new(buildings, houses).find(areas)
	for site: YardSiteFinder.Site in sites:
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


## Schneidet eine Fläche zu und nimmt die übrigen Stücke auf.
func _settle(site: YardSiteFinder.Site) -> void:
	var parts: Array[PackedVector2Array] = [site.outline]
	if site.kind not in [WorldTypes.YardKind.SQUARE, WorldTypes.YardKind.SPORTS]:
		parts = _with_entry(site)
	parts = _fitted(parts)
	if site.kind != WorldTypes.YardKind.SPORTS:
		parts = _fitted(_with_wedges(parts))
	var pieces: Array[PackedVector2Array] = []
	var rests: Array[PackedVector2Array] = []
	for part: PackedVector2Array in parts:
		var open: Array[PackedVector2Array] = [part]
		for outline: PackedVector2Array in OutlineCutter.opened(part, _SLIVER):
			pieces.append(outline)
			open = OutlineCutter.without(open, outline)
		for rest: PackedVector2Array in open:
			rests.append_array(OutlineCutter.opened(rest, _HAIR))
	# Kleine Stücke bleiben nur neben großen, deshalb kommen die großen zuerst.
	pieces.sort_custom(OutlineCutter.is_larger)
	rests.sort_custom(OutlineCutter.is_larger)
	for outline: PackedVector2Array in pieces:
		_store(site, outline, _SMALLEST_REST)
	for outline: PackedVector2Array in rests:
		_store(site, outline, _SMALLEST_GAP)


## Zieht Straßen, Brücken, Hausgärten und schon verplante Flächen samt einem Rand ab.
func _fitted(outlines: Array[PackedVector2Array], margin: float = 0.0) -> Array[PackedVector2Array]:
	var parts: Array[PackedVector2Array] = outlines
	var area: Rect2 = Rect2()
	for outline: PackedVector2Array in outlines:
		var bounds: Rect2 = RoadCorridors.bounds_of(outline)
		area = area.merge(bounds) if area.has_area() else bounds
	for index: PolygonIndex in [roads, bridges, waters, placed] as Array[PolygonIndex]:
		for number: int in index.near(area.grow(margin)):
			parts = OutlineCutter.without_grown(parts, index.outlines[number], margin)
	for number: int in houses.near(area.grow(_HOUSE_GAP + margin)):
		if _buildings[houses.tags[number]].kind in WorldTypes.DWELLINGS:
			parts = OutlineCutter.without_grown(parts, houses.outlines[number], _HOUSE_GAP + margin)
	return parts


## Schließt schmale Zwickel zwischen Hof und Straße. Dort stünde sonst ein Grassplitter mit
## Bordstein, den niemand mähen könnte.
func _with_wedges(parts: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	const RIM: float = 4.0
	const OVERLAP: float = 0.05
	# Das größte Stück greift zuerst zu; die kleineren rechnen mit dem, was es schon hat.
	var result: Array[PackedVector2Array] = OutlineCutter.without_crumbs(parts, _SMALLEST_AREA)
	for number: int in result.size():
		var part: PackedVector2Array = result[number]
		# Freie Fläche rund um das Stück und davon alles, was von jedem Rand weit genug entfernt ist.
		var free: Array[PackedVector2Array] = OutlineCutter.outers(
			Geometry2D.offset_polygon(part, RIM, Geometry2D.JOIN_MITER)
		)
		var core: Array[PackedVector2Array] = free
		for other: PackedVector2Array in result:
			free = OutlineCutter.without(free, other)
			core = OutlineCutter.without_grown(core, other, _WEDGE)
		free = _fitted(free)
		# Was der Kern beim Zurückwachsen nicht erreicht, ist schmal.
		for wide: PackedVector2Array in _fitted(core, _WEDGE):
			free = OutlineCutter.without_grown(free, wide, _WEDGE + _HAIR)
		for wedge: PackedVector2Array in free.filter(_is_wedge):
			for grown: PackedVector2Array in Geometry2D.offset_polygon(wedge, OVERLAP):
				if not Geometry2D.intersect_polygons(grown, part).is_empty():
					result[number] = OutlineCutter.joined(result[number], grown)
	return result


static func _is_wedge(outline: PackedVector2Array) -> bool:
	const SPECK: float = 0.02
	var surface: float = Polygons.area(outline)
	var rim: float = 0.0
	for index: int in outline.size():
		rim += outline[index - 1].distance_to(outline[index])
	return surface > SPECK and (surface < _LARGEST_WEDGE or surface * 2.0 / rim < _THIN_STRIP)


func _store(site: YardSiteFinder.Site, outline: PackedVector2Array, least: float) -> void:
	var tidy: PackedVector2Array = OutlineCutter.tidied(outline)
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


## Verbindet eine abseits gelegene Fläche mit der nächsten erreichbaren Straße.
func _with_entry(site: YardSiteFinder.Site) -> Array[PackedVector2Array]:
	const TOUCHING: float = 0.4
	var result: Array[PackedVector2Array] = [site.outline]
	var is_foot: bool = site.kind == WorldTypes.YardKind.PUBLIC
	var best: float = _ENTRY_REACH
	var from: Vector2 = Vector2.ZERO
	var to: Vector2 = Vector2.ZERO
	for number: int in roads.near(RoadCorridors.bounds_of(site.outline).grow(_ENTRY_REACH)):
		if roads.tags[number] == Way.PATH and not is_foot:
			continue
		var pair: PackedVector2Array = Polygons.closest_points(site.outline, roads.outlines[number])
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
	return OutlineCutter.outers(Geometry2D.merge_polygons(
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
