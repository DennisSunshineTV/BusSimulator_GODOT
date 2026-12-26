class_name TreePlacer
extends RefCounted
## Bestimmt die Pflanzen einer Kachel. Gleiche Kachel ergibt immer denselben Bewuchs,
## damit alle Detailstufen übereinstimmen.


## Sammelt Instanzen einer Art im Speicherformat von [member MultiMesh.buffer].
class Batch:
	extends RefCounted
	const STRIDE: int = 16
	var buffer: PackedFloat32Array = []

	## [param kind] steht im vierten Farbwert und wählt das Fernbild.
	func add(place: Vector3, turn: float, size: Vector3, tint: Color, kind: int) -> void:
		var c: float = cos(turn)
		var s: float = sin(turn)
		buffer.append_array([
			c * size.x, 0.0, s * size.z, place.x,
			0.0, size.y, 0.0, place.y,
			-s * size.x, 0.0, c * size.z, place.z,
			tint.r, tint.g, tint.b, kind,
		])

	func count() -> int:
		return floori(buffer.size() / float(STRIDE))


const _FOREST_SPACING: float = 6.2
const _SCRUB_SPACING: float = 3.2
const _OPEN_SPACING: float = 9.0
const _STREAM_SPACING: float = 6.0

var _world: WorldData
var _index: WorldIndex
var _plots: PlotIndex
var _stands: FastNoiseLite = FastNoiseLite.new()


func _init(world: WorldData, index: WorldIndex, plots: PlotIndex) -> void:
	_world = world
	_index = index
	_plots = plots
	_stands.seed = 77
	_stands.frequency = 1.0 / 260.0


## Pflanzen je Teilstück und Exemplar; Schlüssel (Spalte, Zeile, [method TreeSpecies.kind_of]),
## Koordinaten relativ zur Kachel. [param parts] teilt sie in so viele Stücke je Achse.
## [param on_banks] stellt Gartenpflanzen genau auf die Böschungen der Straßen; aus der Ferne
## genügt das Gelände.
func place(tile: Vector2i, parts: int, on_banks: bool = false) -> Dictionary[Vector3i, Batch]:
	# Jeder Auftrag arbeitet mit eigenen Objekten, siehe WorldData.local().
	return TreePlacer.new(_world.local(), _index, _plots)._plant_all(tile, parts, on_banks)


func _plant_all(tile: Vector2i, parts: int, on_banks: bool) -> Dictionary[Vector3i, Batch]:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = hash(tile)
	var plan: Plan = Plan.new(_world, tile, parts, random)
	plan.gardens = _plots.around(tile)
	_plant_forest(plan)
	_plant_scrub(plan)
	_plant_open_land(plan)
	for plot: Plot in _plots.of(tile):
		for plant: Plot.Plant in plot.plants:
			var ground: float = (
				_index.ground_level(tile).height_at(plant.place) if on_banks
				else _world.height_at(plant.place)
			)
			plan.add_at(plant.species, plant.place, ground, plant.size)
	for point: WorldPoint in WorldIndex.items(_index.points, tile):
		if point.kind == WorldTypes.PointKind.TREE and not _is_on_lane(Vector2(point.position.x, point.position.z)):
			var choice: float = random.randf()
			var species: TreeSpecies.Id = TreeSpecies.Id.LINDEN
			if choice > 0.6:
				species = TreeSpecies.Id.OAK if choice < 0.85 else TreeSpecies.Id.BIRCH
			plan.add(species, Vector2(point.position.x, point.position.z), random.randf_range(0.5, 0.85))
	for entry: Array in WorldIndex.items(_index.lines, tile):
		var line: LinearFeature = entry[0]
		var step: int = entry[1]
		_plant_line(plan, line, step)
	for basin: BasinData in WorldIndex.items(_index.basins, tile):
		if basin.kind == BasinData.Kind.POND:
			_plant_shore(plan, basin, tile)
	return plan.batches


class Plan:
	extends RefCounted
	var batches: Dictionary[Vector3i, Batch] = {}
	var random: RandomNumberGenerator
	var area: Rect2
	## Gestaltete Grundstücke; dort wächst nur, was ihre Planung vorsieht.
	var gardens: Array[Plot] = []
	var _world: WorldData
	var _bounds: Rect2
	var _parts: int

	func _init(
		world: WorldData, tile: Vector2i, parts: int, p_random: RandomNumberGenerator
	) -> void:
		_world = world
		_bounds = world.bounds()
		_parts = parts
		random = p_random
		area = WorldStreamer.tile_rect(tile)

	func add(species: TreeSpecies.Id, at: Vector2, size: float) -> void:
		if species == TreeSpecies.Id.BUSH or not is_cliff(at):
			add_at(species, at, _world.height_at(at), size)

	## An steilen Hängen steht Fels an, siehe terrain.gdshader. Dort wurzelt kein Baum.
	func is_cliff(at: Vector2) -> bool:
		const STEEPEST: float = 0.95
		var step: float = _world.grid_step
		var rise: Vector2 = Vector2(
			_world.height_at(at + Vector2(step, 0.0)) - _world.height_at(at - Vector2(step, 0.0)),
			_world.height_at(at + Vector2(0.0, step)) - _world.height_at(at - Vector2(0.0, step))
		)
		return rise.length() > STEEPEST * step * 2.0

	func is_in_garden(at: Vector2) -> bool:
		for plot: Plot in gardens:
			if plot.contains(at):
				return true
		return false

	func add_at(species: TreeSpecies.Id, at: Vector2, ground: float, size: float) -> void:
		# Kacheln am Rand reichen über die Welt hinaus.
		if not _bounds.has_point(at):
			return
		var local: Vector2 = at - area.position
		var part: Vector2i = Vector2i(local / area.size * _parts).clamp(
			Vector2i.ZERO, Vector2i(_parts - 1, _parts - 1)
		)
		var kind: int = TreeSpecies.kind_of(species, random.randi() % TreeSpecies.VARIANTS)
		var key: Vector3i = Vector3i(part.x, part.y, kind)
		if not batches.has(key):
			batches[key] = Batch.new()
		var width: float = size * random.randf_range(0.88, 1.12)
		var shade: float = random.randf_range(0.84, 1.14)
		batches[key].add(
			Vector3(local.x, ground - 0.08 * minf(size, 1.0), local.y), random.randf_range(0.0, TAU),
			Vector3(width, size, width),
			Color(shade * random.randf_range(0.92, 1.12), shade, shade * random.randf_range(0.85, 1.1)),
			kind
		)


func _plant_forest(plan: Plan) -> void:
	var random: RandomNumberGenerator = plan.random
	var steps: int = int(WorldStreamer.TILE_SIZE / _FOREST_SPACING)
	var spacing: float = WorldStreamer.TILE_SIZE / steps
	for column: int in steps:
		for row: int in steps:
			var at: Vector2 = plan.area.position + Vector2(
				(column + random.randf_range(0.12, 0.88)) * spacing,
				(row + random.randf_range(0.12, 0.88)) * spacing
			)
			var choice: float = random.randf()
			if _world.ground_at(at) != WorldTypes.Ground.FOREST or not _is_clear(at, 3.0):
				continue
			if plan.is_cliff(at):
				if choice < 0.14:
					plan.add(TreeSpecies.Id.BUSH, at, random.randf_range(0.5, 1.0))
				continue
			if not _is_ground(at, 9.0, WorldTypes.Ground.FOREST):
				# Waldsaum mit Sträuchern und kleineren Bäumen.
				if choice < 0.6:
					plan.add(TreeSpecies.Id.BUSH, at, random.randf_range(1.1, 1.9))
				else:
					plan.add(TreeSpecies.Id.OAK, at, random.randf_range(0.5, 0.8))
				continue
			if random.randf() < 0.3:
				# Jungwuchs und Unterholz zwischen den Stämmen.
				var beside: Vector2 = at + Vector2.from_angle(random.randf() * TAU) * 2.4
				var young: float = random.randf_range(0.45, 1.1)
				if _is_clear(beside, 2.0):
					plan.add(TreeSpecies.Id.BUSH, beside, young)
			var stand: float = _stands.get_noise_2dv(at)
			if choice < 0.06:
				plan.add(TreeSpecies.Id.BUSH, at, random.randf_range(0.8, 1.6))
			elif stand > 0.12 and choice < 0.94:
				plan.add(TreeSpecies.Id.SPRUCE, at, random.randf_range(0.72, 1.12))
			elif choice < 0.65:
				plan.add(TreeSpecies.Id.BEECH, at, random.randf_range(0.75, 1.1))
			elif choice < 0.86:
				plan.add(TreeSpecies.Id.OAK, at, random.randf_range(0.85, 1.2))
			elif choice < 0.93:
				plan.add(TreeSpecies.Id.BIRCH, at, random.randf_range(0.8, 1.15))


## Dichtes Gebüsch auf Böschungen und Brachen, bis dicht an die Wege.
func _plant_scrub(plan: Plan) -> void:
	var random: RandomNumberGenerator = plan.random
	var steps: int = int(WorldStreamer.TILE_SIZE / _SCRUB_SPACING)
	var spacing: float = WorldStreamer.TILE_SIZE / steps
	for column: int in steps:
		for row: int in steps:
			var middle: Vector2 = plan.area.position + Vector2(column + 0.5, row + 0.5) * spacing
			if _world.ground_at(middle) != WorldTypes.Ground.SCRUB:
				continue
			var at: Vector2 = middle + Vector2(
				random.randf_range(-0.4, 0.4), random.randf_range(-0.4, 0.4)
			) * spacing
			var choice: float = random.randf()
			if not _is_clear(at, 1.2) or plan.is_in_garden(at):
				continue
			if choice < 0.62:
				plan.add(TreeSpecies.Id.BUSH, at, random.randf_range(0.7, 1.7))
			elif choice < 0.82:
				plan.add(TreeSpecies.Id.FLOWERING, at, random.randf_range(0.8, 1.6))
			elif choice < 0.88 and _is_clear(at, 3.5):
				plan.add(TreeSpecies.Id.OAK if choice < 0.85 else TreeSpecies.Id.BIRCH, at, random.randf_range(0.3, 0.55))


func _plant_open_land(plan: Plan) -> void:
	var random: RandomNumberGenerator = plan.random
	var steps: int = int(WorldStreamer.TILE_SIZE / _OPEN_SPACING)
	var spacing: float = WorldStreamer.TILE_SIZE / steps
	for column: int in steps:
		for row: int in steps:
			var at: Vector2 = plan.area.position + Vector2(
				(column + random.randf()) * spacing, (row + random.randf()) * spacing
			)
			var choice: float = random.randf()
			var size: float = random.randf_range(0.75, 1.2)
			match _world.ground_at(at):
				WorldTypes.Ground.LAWN:
					if choice < 0.34 and not plan.is_in_garden(at) and not _is_on_lane(at):
						_plant_garden(plan, at, choice, size)
				WorldTypes.Ground.MEADOW:
					if choice < 0.02 and _is_clear(at, 9.0):
						plan.add(TreeSpecies.Id.OAK, at, size * 0.85)
					elif choice < 0.045 and _is_clear(at, 6.0):
						plan.add(TreeSpecies.Id.FRUIT, at, size)
					elif choice < 0.1 and _is_clear(at, 5.0):
						plan.add(TreeSpecies.Id.BUSH, at, size * 1.2)
				WorldTypes.Ground.ROCK:
					if choice < 0.12 and _is_clear(at, 5.0):
						plan.add(TreeSpecies.Id.BIRCH if choice < 0.04 else TreeSpecies.Id.BUSH, at, size * 0.7)


func _plant_garden(plan: Plan, at: Vector2, choice: float, size: float) -> void:
	if choice < 0.09:
		if _is_clear(at, 4.0):
			plan.add(TreeSpecies.Id.FRUIT, at, size * 0.9)
	elif choice < 0.13:
		if _is_clear(at, 6.0):
			var tall: TreeSpecies.Id = TreeSpecies.Id.LINDEN
			if choice > 0.105:
				tall = TreeSpecies.Id.BIRCH if choice < 0.12 else TreeSpecies.Id.SPRUCE
			plan.add(tall, at, size * 0.55)
	elif choice < 0.34 and _is_clear(at, 1.5):
		var low: TreeSpecies.Id = TreeSpecies.Id.BUSH
		if choice > 0.22:
			low = TreeSpecies.Id.FLOWERING if choice < 0.3 else TreeSpecies.Id.THUJA
		plan.add(low, at, size * 0.8)


## Ufergehölze an Bächen und geschnittene Hecken.
func _plant_line(plan: Plan, line: LinearFeature, step: int) -> void:
	var random: RandomNumberGenerator = plan.random
	var a: Vector2 = Vector2(line.points[step].x, line.points[step].z)
	var b: Vector2 = Vector2(line.points[step + 1].x, line.points[step + 1].z)
	var length: float = a.distance_to(b)
	var side: Vector2 = (b - a).orthogonal().normalized()
	if line.kind == WorldTypes.LineKind.HEDGE and not _index.is_trimmed(line):
		for number: int in int(length / 0.7):
			var spot: Vector2 = a.lerp(b, number * 0.7 / length)
			if not _is_on_lane(spot):
				plan.add(TreeSpecies.Id.BUSH, spot, 0.72)
	elif line.kind == WorldTypes.LineKind.STREAM:
		for number: int in int(length / _STREAM_SPACING + random.randf()):
			var out: float = random.randf_range(2.4, 5.0) * (1.0 if random.randf() < 0.5 else -1.0)
			var at: Vector2 = a.lerp(b, random.randf()) + side * out
			var choice: float = random.randf()
			if choice > 0.7 or not _is_clear(at, 3.0):
				continue
			if choice < 0.3:
				plan.add(TreeSpecies.Id.BUSH, at, random.randf_range(0.9, 1.7))
			else:
				plan.add(TreeSpecies.Id.BEECH, at, random.randf_range(0.45, 0.7))


## Einzelne Gehölze am Teich; dazwischen bleibt das Ufer offen.
func _plant_shore(plan: Plan, pond: BasinData, tile: Vector2i) -> void:
	const EVERY: int = 4
	var random: RandomNumberGenerator = plan.random
	var outward: PackedVector2Array = pond.outward()
	for index: int in range(0, pond.outline.size(), EVERY):
		if WorldStreamer.tile_of(pond.outline[index]) != tile:
			continue
		var at: Vector2 = pond.outline[index] + outward[index] * random.randf_range(2.8, 6.5)
		var choice: float = random.randf()
		var size: float = random.randf_range(0.8, 1.2)
		if choice > 0.55 or plan.is_in_garden(at) or not _is_clear(at, 1.5):
			continue
		if choice < 0.33:
			plan.add(TreeSpecies.Id.BUSH, at, size * 1.4)
		else:
			plan.add(TreeSpecies.Id.BIRCH if choice > 0.47 else TreeSpecies.Id.BEECH, at, size * 0.6)


## Das Raster von [method WorldData.is_occupied] ist gröber als die Fahrbahnränder.
func _is_on_lane(at: Vector2) -> bool:
	const REACH: float = 8.0
	var spot: RoadSpot = _index.road_spot(at, REACH)
	return spot != null and absf(spot.offset) < spot.half() + 0.3


func _is_clear(at: Vector2, distance: float) -> bool:
	for offset: Vector2 in [
		Vector2.ZERO, Vector2(distance, 0), Vector2(-distance, 0), Vector2(0, distance),
		Vector2(0, -distance)
	] as Array[Vector2]:
		if _world.is_occupied(at + offset):
			return false
	return true


func _is_ground(at: Vector2, distance: float, kind: WorldTypes.Ground) -> bool:
	for offset: Vector2 in [
		Vector2(distance, 0), Vector2(-distance, 0), Vector2(0, distance), Vector2(0, -distance)
	] as Array[Vector2]:
		if _world.ground_at(at + offset) != kind:
			return false
	return true
