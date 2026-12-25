class_name CarPlacer
extends RefCounted
## Bestimmt alle geparkten Autos einer Kachel, für Darstellung und Kollision dieselben.

const _STREETS: Array[WorldTypes.RoadClass] = [
	WorldTypes.RoadClass.LOCAL, WorldTypes.RoadClass.LIVING
]
## Schmalere Straßen bleiben frei, damit der Bus noch vorbeikommt.
const _NARROWEST_STREET: float = 5.2
const _SLOT: float = 6.4
## Freier Abstand zu Kreuzungen, Zufahrten und Haltestellen.
const _JUNCTION_GAP: float = 9.0
const _ENTRY_GAP: float = 3.0
const _STOP_GAP: float = 18.0
const _HALF_CAR: float = 0.95

var _world: WorldData
var _index: WorldIndex
var _plots: PlotIndex
var _bounds: Rect2


func _init(world: WorldData, index: WorldIndex, plots: PlotIndex) -> void:
	_world = world
	_bounds = world.bounds()
	_index = index
	_plots = plots


func place(tile: Vector2i) -> Array[CarSpot]:
	var spots: Array[CarSpot] = []
	_park_on_plots(spots, tile)
	_park_in_yards(spots, tile)
	var streets: Dictionary[int, bool] = {}
	for part: Vector3i in WorldIndex.items(_index.roads, tile):
		streets[part.x] = true
	for number: int in streets:
		if _allows_parking(number):
			_park_along(spots, number, tile)
	# Höfe am Rand reichen über das Spielgebiet hinaus.
	return spots.filter(func(spot: CarSpot) -> bool:
		return _bounds.has_point(Vector2(spot.place.origin.x, spot.place.origin.z))
	)


func _park_on_plots(spots: Array[CarSpot], tile: Vector2i) -> void:
	var ground: GroundLevel = null
	for plot: Plot in _plots.of(tile):
		for car: Plot.Car in plot.cars:
			if ground == null:
				ground = _index.ground_level(tile)
			var level: GroundLevel = ground
			var decks: Array[PavingDeck] = []
			for patch: Plot.Patch in plot.patches:
				if Geometry2D.is_point_in_polygon(car.place, patch.corners):
					decks.append(PavingDeck.create(patch, ground))
			spots.append(CarSpot.on_ground(
				car.place, car.heading, car.look,
				func(at: Vector2) -> float:
					var height: float = level.height_at(at)
					for deck: PavingDeck in decks:
						height = maxf(height, deck.height_at(at))
					return height
			))


## Besetzt einen Teil der Stellplätze; wie viele, hängt vom Hof ab.
func _park_in_yards(spots: Array[CarSpot], tile: Vector2i) -> void:
	const PLAY: Vector2 = Vector2(0.16, 0.3)
	var area: Rect2 = WorldStreamer.tile_rect(tile)
	for yard: YardData in WorldIndex.items(_index.yards, tile):
		if yard.rows.is_empty():
			continue
		var level: GroundLevel = _index.ground_level(tile)
		var random: RandomNumberGenerator = RandomNumberGenerator.new()
		random.seed = yard.variation
		var share: float = random.randf_range(0.2, 0.7)
		for row: BayRow in yard.rows:
			for bay: int in row.count:
				var is_used: bool = random.randf() < share
				var look: int = random.randi() & 0xFFFFFF
				var is_reversed: bool = random.randf() < 0.2
				var at: Vector2 = row.center_of(bay) + row.along * random.randf_range(-PLAY.x, PLAY.x)
				at += row.inward * random.randf_range(-PLAY.y, PLAY.y) * (0.3 if row.is_parallel else 1.0)
				if not is_used or not area.has_point(row.center_of(bay)) or _is_obstructed(at, tile):
					continue
				var heading: Vector2 = row.along if row.is_parallel else row.inward
				spots.append(CarSpot.on_ground(at, -heading if is_reversed else heading, look, level.deck_height_at))


## Ob auf dem Stellplatz etwas anderes steht, etwa Glascontainer.
func _is_obstructed(spot: Vector2, tile: Vector2i) -> bool:
	const ROOM: float = 3.4
	for number: int in _index.fixtures.get(tile, PackedInt32Array()) as PackedInt32Array:
		if spot.distance_to(Vector2(_world.fixtures[number].x, _world.fixtures[number].y)) < ROOM:
			return true
	return false


## Nur ruhige Wohnstraßen ohne Buslinie.
func _allows_parking(number: int) -> bool:
	var segment: RoadSegment = _index.geometries[number].segment
	return (
		segment.road_class in _STREETS and segment.in_town and segment.width >= _NARROWEST_STREET
		and not segment.bridge and not segment.tunnel and not _index.bus_roads.has(number)
	)


## Stellt Autos entlang einer Straßenseite ab. Der Zufall hängt nur von der Straße ab, damit
## alle Kacheln, durch die sie führt, dasselbe Ergebnis erhalten.
func _park_along(spots: Array[CarSpot], number: int, tile: Vector2i) -> void:
	var geometry: RoadGeometry = _index.geometries[number]
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = hash(number * 7919)
	var density: float = random.randf_range(0.08, 0.38)
	var is_right: bool = random.randf() < 0.5
	var entries: Array[Vector3] = []
	var has_entries: bool = false
	var at: float = _JUNCTION_GAP
	while at < geometry.length() - _JUNCTION_GAP:
		var is_used: bool = random.randf() < density
		var look: int = random.randi() & 0xFFFFFF
		var along: float = at + random.randf_range(-0.3, 0.3)
		var is_wrong_way: bool = random.randf() < 0.08
		at += _SLOT
		if not is_used:
			continue
		var side: float = geometry.half_at(along) - _HALF_CAR - 0.12
		side = side if is_right else -side
		var center: Vector3 = geometry.sample(along, side)
		var place_2d: Vector2 = Vector2(center.x, center.z)
		if WorldStreamer.tile_of(place_2d) != tile:
			continue
		if not has_entries:
			entries = _entries_around(tile)
			has_entries = true
		if _is_blocked(place_2d, entries):
			continue
		spots.append(CarSpot.on_road(geometry, along, side, is_right != is_wrong_way, look))


## Zufahrten der Grundstücke: Mitte am Gehweg und halbe Breite.
func _entries_around(tile: Vector2i) -> Array[Vector3]:
	var entries: Array[Vector3] = []
	for plot: Plot in _plots.around(tile):
		for patch: Plot.Patch in plot.patches:
			if patch.is_entry:
				var middle: Vector2 = (patch.corners[0] + patch.corners[1]) * 0.5
				entries.append(
					Vector3(middle.x, middle.y, patch.corners[0].distance_to(patch.corners[1]) * 0.5)
				)
	return entries


func _is_blocked(at: Vector2, entries: Array[Vector3]) -> bool:
	const REACH: float = 6.0
	for entry: Vector3 in entries:
		if entry.z > 1.0 and at.distance_to(Vector2(entry.x, entry.y)) < entry.z + _ENTRY_GAP + 1.0:
			return true
	for stop: BusStop in _world.bus_stops:
		if at.distance_to(Vector2(stop.position.x, stop.position.z)) < _STOP_GAP:
			return true
	for point: WorldPoint in WorldIndex.items(_index.points, WorldStreamer.tile_of(at)):
		if (
			point.kind in [WorldTypes.PointKind.CROSSING, WorldTypes.PointKind.CLOSURE]
			and at.distance_to(Vector2(point.position.x, point.position.z)) < REACH
		):
			return true
	return false


## Vereinfachte Kästen für die Kollision, relativ zu [param origin].
static func add_obstacles(target: SurfaceBuilder, spots: Array[CarSpot], origin: Vector3) -> void:
	for spot: CarSpot in spots:
		var shape: CarShape = CarShape.create(spot.model)
		var half: Vector3 = Vector3(
			CarShape.sample(shape.width, shape.length * 0.5), 0.6, shape.length * 0.5
		)
		target.add_box(
			spot.place.origin + spot.place.basis.y * 0.8 - origin,
			spot.place.basis * Basis.from_scale(half)
		)
