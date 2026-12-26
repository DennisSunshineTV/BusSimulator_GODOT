class_name PlotSite
extends RefCounted
## Ausgemessenes Grundstück während der Planung: Lage der Gebäude in eigenen Koordinaten und
## freie Plätze.


## Tür oder Tor in eigenen Koordinaten.
class Opening:
	extends RefCounted
	var center: Vector2
	## Aus dem Gebäude heraus.
	var out: Vector2
	var half_width: float


## Zäune, Hecken und Mauern lassen neben der Fahrbahn Platz für breite Fahrzeuge.
const ROAD_CLEARANCE: float = 0.65
## So weit bleibt es in schmalen Straßen beiderseits der Mitte frei, damit ein Bus samt Überhang
## hindurchkommt; in Gassen, in denen er Hausecken ausweicht, noch weiter.
const _LANE_HALF: float = 2.7
const _ALLEY_HALF: float = 3.6
## An Kreuzungen schwenkt die Front eines Busses über den Fahrbahnrand hinaus.
const JUNCTION_CLEARANCE: float = 1.4

var plot: Plot
var random: RandomNumberGenerator = RandomNumberGenerator.new()
## Wohnhaus in eigenen Koordinaten.
var house: Rect2
## Alle eigenen Gebäude zusammen.
var built: Rect2
## Umriss des Grundstücks.
var area: Rect2
var house_model: BuildingModel

var _world: WorldData
var _index: WorldIndex
## Grundrisse aller Gebäude ringsum in Weltkoordinaten.
var _footprints: Array[PackedVector2Array] = []
var _footprint_bounds: Array[Rect2] = []
## Fahrbahnen ringsum mit dem freizuhaltenden Streifen daneben.
var _roadsides: Array[PackedVector2Array] = []
## Belegte Stellen: Ort und Radius.
var _taken: Array[Vector3] = []


func _init(world: WorldData, index: WorldIndex, p_plot: Plot) -> void:
	_world = world
	_index = index
	plot = p_plot
	random.seed = hash(plot.house.variation)
	house = _local_box(plot.house.footprint)
	built = house
	for tile: Vector2i in _tiles_of(plot.bounds.grow(JUNCTION_CLEARANCE)):
		_add_roadsides(tile)
	for building: BuildingData in plot.buildings:
		built = built.merge(_local_box(building.footprint))
	area = _local_box(plot.outline)
	house_model = BuildingModel.create(plot.house, world, index)
	for building: BuildingData in index.buildings_in(plot.bounds.grow(2.0)):
		_footprints.append(building.footprint)
		_footprint_bounds.append(building.bounds)


static func _tiles_of(box: Rect2) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var first: Vector2i = WorldStreamer.tile_of(box.position)
	var last: Vector2i = WorldStreamer.tile_of(box.end)
	for x: int in range(first.x, last.x + 1):
		for y: int in range(first.y, last.y + 1):
			result.append(Vector2i(x, y))
	return result


func _add_roadsides(tile: Vector2i) -> void:
	var near: Rect2 = plot.bounds.grow(JUNCTION_CLEARANCE)
	var outlines: Array[PackedVector2Array] = []
	for part: Vector3i in WorldIndex.items(_index.roads, tile):
		var geometry: RoadGeometry = _index.geometries[part.x]
		if geometry.segment.is_drivable() and not geometry.segment.tunnel:
			var narrowest: float = geometry.halves[part.y]
			for step: int in range(part.y, part.z + 1):
				narrowest = minf(narrowest, geometry.halves[step])
			outlines.append(RoadCorridors.of_road(
				geometry, part.y, part.z, 0.0, maxf(ROAD_CLEARANCE, _free_half(narrowest) - narrowest)
			))
	for junction: RoadJunction in WorldIndex.items(_index.junctions, tile):
		outlines.append_array(RoadCorridors.of_junction(junction, 0.0, JUNCTION_CLEARANCE))
	for outline: PackedVector2Array in outlines:
		if RoadCorridors.bounds_of(outline).intersects(near):
			_roadsides.append(outline)


## Wie weit eine Einfriedung von der Grundstücksgrenze abrücken muss, damit neben der Fahrbahn
## genug Platz bleibt.
func road_setback(from: Vector2, to: Vector2) -> float:
	const REACH: float = 12.0
	const SHARES: Array[float] = [0.02, 0.25, 0.75, 0.98]
	var spot: RoadSpot = _index.road_spot((from + to) * 0.5, REACH)
	if spot == null:
		return 0.0
	var result: float = spot.half() + ROAD_CLEARANCE - absf(spot.offset)
	# In einer Biegung kommt die Fahrbahn den Enden näher als der Mitte.
	for share: float in SHARES:
		var beside: RoadSpot = _index.road_spot(from.lerp(to, share), REACH)
		if beside != null:
			result = maxf(result, _free_half(beside.half()) - absf(beside.offset))
	return result


## Freie Breite ab der Straßenmitte, je nach halber Breite der Fahrbahn.
static func _free_half(half: float) -> float:
	const ALLEY: float = 1.5
	const STREET: float = 1.9
	return lerpf(_ALLEY_HALF, _LANE_HALF, clampf(inverse_lerp(ALLEY, STREET, half), 0.0, 1.0))


func _local_box(outline: PackedVector2Array) -> Rect2:
	var box: Rect2 = Rect2(plot.to_local(outline[0]), Vector2.ZERO)
	for point: Vector2 in outline:
		box = box.expand(plot.to_local(point))
	return box


func chance(probability: float) -> bool:
	return random.randf() < probability


func between(low: float, high: float) -> float:
	return random.randf_range(low, high)


func model_of(building: BuildingData) -> BuildingModel:
	return house_model if building == plot.house else BuildingModel.create(building, _world, _index)


## Öffnungen einer Art als Durchgänge am Boden.
func openings_of(model: BuildingModel, kind: BuildingModel.Opening) -> Array[Opening]:
	var result: Array[Opening] = []
	for panel: BuildingModel.WallPanel in model.panels:
		if panel.kind != kind or panel.up.y < 0.99:
			continue
		var is_low: bool = panel.origin.y < model.floor_height + 0.3
		if not is_low or panel.size.y < 1.9:
			continue
		var middle: Vector3 = panel.at(panel.size.x * 0.5, 0.0)
		var facing: Vector3 = panel.right.cross(panel.up)
		var opening: Opening = Opening.new()
		opening.center = plot.to_local(Vector2(middle.x, middle.z))
		var out: Vector2 = Vector2(facing.x, facing.z)
		opening.out = Vector2(out.dot(plot.along), out.dot(plot.inward))
		opening.half_width = panel.size.x * 0.5
		result.append(opening)
	return result


## Wege vor den Türen der Geschäfte ringsum in Weltkoordinaten; dort steht keine Einfriedung.
func shop_ways() -> Array[PackedVector2Array]:
	const LENGTH: float = 7.0
	var result: Array[PackedVector2Array] = []
	for building: BuildingData in _index.buildings_in(plot.bounds.grow(LENGTH)):
		if not InteriorPlan.is_enterable(building):
			continue
		var way: PackedVector2Array = InteriorPlan.way_to(model_of(building), LENGTH)
		if not way.is_empty():
			result.append(way)
	return result


## Tiefe, in der das Grundstück an dieser Stelle am Gehweg beginnt; NAN ohne Straße davor.
func street_edge(x: float) -> float:
	var nearest: float = NAN
	for edge: Plot.Edge in plot.sides:
		if edge.limit != Plot.Limit.STREET:
			continue
		var a: Vector2 = plot.to_local(edge.from)
		var b: Vector2 = plot.to_local(edge.to)
		if (a.x <= x) == (b.x <= x):
			continue
		var depth: float = remap(x, a.x, b.x, a.y, b.y)
		if is_nan(nearest) or depth < nearest:
			nearest = depth
	return nearest


## Wie [method street_edge], aber 0 ohne Straße davor.
func front_edge(x: float) -> float:
	var edge: float = street_edge(x)
	return 0.0 if is_nan(edge) else edge


## Platz zwischen Gehweg und Haus.
func front_gap() -> float:
	return house.position.y - front_edge(house.get_center().x)


## Ob an einer Stelle in eigenen Koordinaten schon Pflaster oder ein Beet liegt.
func is_paved(local: Vector2) -> bool:
	var place: Vector2 = plot.to_world(local)
	for patch: Plot.Patch in plot.patches:
		if Polygons.contains(patch.corners, place):
			return true
	return false


## Viereck in eigenen Koordinaten; [code]null[/code], wenn es über das Grundstück hinausragt
## oder ein Gebäude im Weg steht.
func add_patch(corners: PackedVector2Array, paving: Plot.Paving, is_entry: bool) -> Plot.Patch:
	for corner: Vector2 in corners:
		if is_nan(corner.y):
			return null
	var outline: PackedVector2Array = []
	for corner: Vector2 in corners:
		outline.append(plot.to_world(corner))
		if not is_entry and not plot.contains(outline[-1]):
			return null
	if is_built_over(outline):
		return null
	var patch: Plot.Patch = Plot.Patch.new()
	patch.corners = outline
	patch.paving = paving
	patch.is_entry = is_entry
	plot.patches.append(patch)
	return patch


## Rechteck von [param from] bis [param to] in eigenen Koordinaten.
func add_rect(from: Vector2, to: Vector2, paving: Plot.Paving) -> Plot.Patch:
	return add_patch([from, Vector2(to.x, from.y), to, Vector2(from.x, to.y)], paving, false)


## Zufahrt oder Weg vom Gehweg bis zu den hinteren Ecken; [code]null[/code], wo keine gerade
## Fläche dorthin führt.
func add_entry(back_left: Vector2, back_right: Vector2, paving: Plot.Paving) -> Plot.Patch:
	const SPECK: float = 0.05
	var left: Vector2 = Vector2(back_left.x, street_edge(back_left.x))
	var right: Vector2 = Vector2(back_right.x, street_edge(back_right.x))
	# An Straßenecken liegt der Gehweg teils neben oder hinter dem Haus.
	if left.y > back_left.y + SPECK or right.y > back_right.y + SPECK:
		return null
	if _crosses_lane(left, right, back_right, back_left):
		return null
	return add_patch([left, right, back_right, back_left], paving, true)


## Ob ein Viereck in eigenen Koordinaten über eine Fahrbahn reicht.
func _crosses_lane(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	const PROBES: int = 3
	const LEVEL: float = 3.0
	if is_nan(a.y) or is_nan(b.y):
		return false
	var hits: int = 0
	for across: int in PROBES:
		for along: int in PROBES:
			var share: Vector2 = Vector2(across + 0.5, along + 0.5) / PROBES
			var place: Vector2 = plot.to_world(a.lerp(b, share.x).lerp(d.lerp(c, share.x), share.y))
			if _index.lane_at(Vector3(place.x, _world.height_at(place), place.y), null, LEVEL) != null:
				hits += 1
	return hits > 1


## Ob ein Gebäude in das Vieleck ragt.
func is_built_over(outline: PackedVector2Array) -> bool:
	var inner: Array[PackedVector2Array] = Geometry2D.offset_polygon(outline, -0.12)
	if inner.is_empty():
		return true
	var box: Rect2 = Rect2(outline[0], Vector2.ZERO)
	for point: Vector2 in outline:
		box = box.expand(point)
	for index: int in _footprints.size():
		if (
			_footprint_bounds[index].intersects(box)
			and not Geometry2D.intersect_polygons(inner[0], _footprints[index]).is_empty()
		):
			return true
	return false


## Ob an einer Stelle (Weltkoordinaten) Platz für etwas mit diesem Radius ist.
func is_free(place: Vector2, radius: float) -> bool:
	if not plot.contains(place) or is_on_lane(place):
		return false
	for edge: Plot.Edge in plot.sides:
		if _distance(place, edge.from, edge.to) < radius * 0.8:
			return false
	for index: int in _footprints.size():
		if not _footprint_bounds[index].grow(radius).has_point(place):
			continue
		if _polygon_distance(place, _footprints[index]) < radius:
			return false
	for patch: Plot.Patch in plot.patches:
		if patch.paving != Plot.Paving.BED and _polygon_distance(place, patch.corners) < radius * 0.5:
			return false
	for other: Vector3 in _taken:
		if place.distance_to(Vector2(other.x, other.y)) < other.z + radius:
			return false
	return true


func take(place: Vector2, radius: float) -> void:
	_taken.append(Vector3(place.x, place.y, radius))


## Ob eine Stelle auf einer Fahrbahn oder dicht daneben liegt.
func is_on_lane(place: Vector2) -> bool:
	return _roadsides.any(func(outline: PackedVector2Array) -> bool:
		return Geometry2D.is_point_in_polygon(place, outline)
	)


## Auf Fahrbahnen wächst nichts; manches Grundstück reicht über seine Straße hinweg.
func add_plant(species: TreeSpecies.Id, place: Vector2, size: float) -> void:
	if is_on_lane(place):
		return
	var plant: Plot.Plant = Plot.Plant.new()
	plant.species = species
	plant.place = place
	plant.size = size
	plot.plants.append(plant)
	take(place, TreeSpecies.of(species).crown_radius * size * 0.7)


## Setzt eine Pflanze, wenn dort Platz ist.
func try_plant(species: TreeSpecies.Id, place: Vector2, size: float) -> bool:
	var radius: float = minf(TreeSpecies.of(species).crown_radius * size, 2.6)
	if not is_free(place, radius):
		return false
	add_plant(species, place, size)
	return true


func add_item(thing: Plot.Thing, place: Vector2, facing: Vector2, radius: float) -> void:
	var item: Plot.Item = Plot.Item.new()
	item.thing = thing
	item.place = place
	item.turn = atan2(facing.x, facing.y)
	item.look = random.randi() & 0xFFFF
	plot.items.append(item)
	take(place, radius)


static func _distance(place: Vector2, a: Vector2, b: Vector2) -> float:
	return Geometry2D.get_closest_point_to_segment(place, a, b).distance_to(place)


## Abstand zu einem Vieleck; 0 im Inneren.
static func _polygon_distance(place: Vector2, outline: PackedVector2Array) -> float:
	if Polygons.contains(outline, place):
		return 0.0
	var best: float = INF
	for index: int in outline.size():
		best = minf(best, _distance(place, outline[index - 1], outline[index]))
	return best


## Teile einer Strecke, die nicht näher als [param clearance] an einem Gebäude liegen und
## neben der Fahrbahn Platz lassen.
func open_parts(from: Vector2, to: Vector2, clearance: float) -> Array[PackedVector2Array]:
	var parts: Array[PackedVector2Array] = [PackedVector2Array([from, to])]
	var box: Rect2 = Rect2(from, Vector2.ZERO).expand(to).grow(clearance)
	for index: int in _footprints.size():
		if not _footprint_bounds[index].intersects(box):
			continue
		var grown: Array[PackedVector2Array] = Geometry2D.offset_polygon(_footprints[index], clearance)
		if grown.is_empty():
			continue
		parts = _clipped(parts, grown[0])
	for outline: PackedVector2Array in _roadsides:
		parts = _clipped(parts, outline)
	return parts


static func _clipped(
	parts: Array[PackedVector2Array], outline: PackedVector2Array
) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for part: PackedVector2Array in parts:
		result.append_array(Geometry2D.clip_polyline_with_polygon(part, outline))
	return result
