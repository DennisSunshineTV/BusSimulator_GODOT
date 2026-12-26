extends TestCase
## Bäche fließen in ihrem Bett bergab und unter Straßen hindurch.

static var _world: WorldData
static var _index: WorldIndex
static var _streams: Array[LinearFeature] = []


func _load_world() -> void:
	if _world != null:
		return
	_world = load(WorldData.PATH)
	_index = WorldIndex.create(_world)
	for line: LinearFeature in _world.linear_features:
		if line.kind == WorldTypes.LineKind.STREAM:
			_streams.append(line)


func test_water_runs_downhill() -> void:
	const STEEPEST_RISE: float = 0.03
	_load_world()
	var fall: float = 0.0
	var climb: float = 0.0
	var steepest: float = 0.0
	for stream: LinearFeature in _streams:
		for step: int in range(1, stream.points.size()):
			var part: Vector3 = stream.points[step] - stream.points[step - 1]
			var run: float = maxf(Vector2(part.x, part.z).length(), 0.1)
			fall += maxf(-part.y, 0.0)
			climb += maxf(part.y, 0.0)
			steepest = maxf(steepest, part.y / run)
	check(_streams.size() > 20, "Bäche vorhanden: %d" % _streams.size())
	check(climb < fall * 0.25, "Bäche fallen %.0f m und steigen %.0f m" % [fall, climb])
	check(steepest < STEEPEST_RISE, "steilster Anstieg %.2f" % steepest)


## Außerhalb von Straßen, Höfen und Häusern darf kein Gelände durch das Wasser stoßen.
func test_water_is_never_buried_in_open_ground() -> void:
	_load_world()
	var buried: int = 0
	var count: int = 0
	for stream: LinearFeature in _streams:
		for point: Vector3 in stream.points:
			var place: Vector2 = Vector2(point.x, point.z)
			# Unter Straßen, Höfen und Häusern fließt er im Rohr.
			if _world.is_occupied(place) or _is_near_house(place):
				continue
			count += 1
			if _world.surface_height_at(place) > point.y:
				buried += 1
	check(buried <= count * 0.015, "%d von %d Stellen unter der Erde" % [buried, count])


func _is_near_house(place: Vector2) -> bool:
	const REACH: float = 6.0
	for corner: Vector2 in [
		Vector2.ZERO, Vector2(REACH, 0.0), Vector2(-REACH, 0.0), Vector2(0.0, REACH), Vector2(0.0, -REACH)
	] as Array[Vector2]:
		if _index.is_inside_building(place + corner):
			return true
	return false


func test_streams_pass_below_roads() -> void:
	_load_world()
	var wet: PackedStringArray = []
	for stream: LinearFeature in _streams:
		for step: int in range(1, stream.points.size()):
			var a: Vector2 = Vector2(stream.points[step - 1].x, stream.points[step - 1].z)
			var b: Vector2 = Vector2(stream.points[step].x, stream.points[step].z)
			for entry: Vector3i in WorldIndex.items(_index.roads, WorldStreamer.tile_of(a)):
				var road: RoadGeometry = _index.geometries[entry.x]
				for number: int in range(entry.y + 1, entry.z + 1):
					var from: Vector3 = road.points[number - 1]
					var to: Vector3 = road.points[number]
					var hit: Variant = Geometry2D.segment_intersects_segment(
						a, b, Vector2(from.x, from.z), Vector2(to.x, to.z)
					)
					if hit != null and minf(from.y, to.y) < stream.points[step].y + 0.3:
						wet.append(str((hit as Vector2).round()))
	check(wet.is_empty(), "Bach liegt höher als die Straße bei %s" % ", ".join(wet))
