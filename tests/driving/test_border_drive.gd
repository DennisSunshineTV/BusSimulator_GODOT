extends TestCase
## Fährt an den Rand des Spielgebiets: Sperren und Wände müssen einen Bus aufhalten.

var _fixture: WorldFixture
var _drive: BusDrive
var _told: PackedStringArray = []


func _setup() -> void:
	_fixture = await WorldFixture.shared(get_tree())
	GameSession.bus = BusSpec.Id.SOLO
	GameSession.mode = GameSession.Mode.FREE
	GameSession.start = GameSession.find_start("Im Sässel", "Mayen")
	_drive = await _fixture.create_drive(self)
	_told.clear()
	_drive._border.notice.connect(func(text: String) -> void: _told.append(text))


## Stellt den Bus auf und wartet, bis dort fester Boden geladen ist.
func _stand(anchors: PackedVector3Array) -> void:
	_drive._move_to(anchors)
	await check_eventually(_drive.is_ready_to_drive, 20.0, "Kollision geladen")


func _full_throttle(duration: float) -> void:
	_drive.bus.controls.parking_brake = false
	_drive.bus.powertrain.selector = Powertrain.Selector.DRIVE
	for _step: int in roundi(duration * 120.0):
		_drive.bus.controls.throttle = 1.0
		await get_tree().physics_frame


func _front() -> Vector2:
	var section: BusSection = _drive.bus.sections[0]
	var place: Vector3 = section.global_transform * Vector3(0.0, 0.0, section.local_z(section.segment.front))
	return Vector2(place.x, place.z)


func _closure_on(ref: String) -> WorldPoint:
	for point: WorldPoint in _fixture.world.points:
		if point.kind == WorldTypes.PointKind.CLOSURE:
			var spot: RoadSpot = _fixture.index.road_spot(BorderWatch.place_of(point), 1.0)
			if spot.geometry.segment.ref == ref:
				return point
	return null


func test_closure_stops_the_bus() -> void:
	const RUN: float = 40.0
	await _setup()
	_drive.driver.is_enabled = false
	var closure: WorldPoint = _closure_on("K 52")
	var place: Vector2 = BorderWatch.place_of(closure)
	var inward: Vector3 = Vector3(closure.facing.x, 0.0, closure.facing.y)
	await _stand(BusPlacement.anchors_at(
		_fixture.index, _drive.bus.anchor_stations(), closure.position + inward * RUN, -closure.facing
	))
	await _full_throttle(12.0)
	var rest: float = (_front() - place).dot(closure.facing)
	check(rest > -0.3 and rest < 3.0, "Bus steht %.1f m vor der Sperre" % rest)
	check(_drive.bus.speed_kmh() < 4.0, "Bus kommt zum Stehen: %.0f km/h" % _drive.bus.speed_kmh())
	check(_drive.bus.sections[0].global_basis.y.y > 0.95, "Bus bleibt auf den Rädern")
	check_equal(_told.size(), 1, "Ein Hinweis auf die Sperre")
	# Wer außen herum gefahren ist, kommt mit dem Zurücksetzen wieder vor die Sperre.
	await _stand(BusPlacement.anchors_at(
		_fixture.index, _drive.bus.anchor_stations(), closure.position - inward * 35.0, -closure.facing
	))
	_drive.reset_bus()
	await check_eventually(_drive.is_ready_to_drive, 20.0, "Kollision geladen")
	var back: BusSection = _drive.bus.sections[-1]
	var tail: Vector3 = back.global_transform * Vector3(0.0, 0.0, back.local_z(back.segment.back))
	var before: float = (Vector2(tail.x, tail.z) - place).dot(closure.facing)
	check(before > 1.0 and before < 12.0, "Heck %.1f m vor der Sperre" % before)
	var heading: Vector3 = -back.global_basis.z
	check(Vector2(heading.x, heading.z).dot(closure.facing) > 0.8, "Bus zeigt ins Spielgebiet")
	_drive.free()


## Abseits der Straßen hält eine unsichtbare Wand den Bus auf.
func test_wall_stops_the_bus_on_a_field() -> void:
	const RUN: float = 34.0
	await _setup()
	_drive.driver.is_enabled = false
	var edge: float = _fixture.world.bounds().position.x
	var row: float = _level_field(edge, RUN + _drive.bus.spec.length)
	check(not is_nan(row), "Ebenes Feld am Westrand gefunden")
	var anchors: PackedVector3Array = []
	for station: float in _drive.bus.anchor_stations():
		var place: Vector2 = Vector2(edge + RUN + station, row)
		anchors.append(Vector3(place.x, _fixture.world.height_at(place), place.y))
	await _stand(anchors)
	await _full_throttle(16.0)
	var rest: float = _front().x - edge
	check(rest > -0.3 and rest < 2.0, "Bus steht %.1f m vor dem Rand" % rest)
	check(_drive.bus.speed_kmh() < 4.0, "Bus kommt zum Stehen: %.0f km/h" % _drive.bus.speed_kmh())
	check(_drive.bus.sections[0].global_basis.y.y > 0.95, "Bus bleibt auf den Rädern")
	check(_told.has("Hier endet das Spielgebiet"), "Hinweis auf den Rand: %s" % [_told])
	_drive.free()


## Zeile am Westrand, an der das Gelände auf [param length] Metern eben und frei ist, oder NAN.
func _level_field(edge: float, length: float) -> float:
	const STEEP: float = 0.05
	const OPEN: Array[WorldTypes.Ground] = [
		WorldTypes.Ground.MEADOW, WorldTypes.Ground.FIELD_CROP, WorldTypes.Ground.FIELD_SOIL,
		WorldTypes.Ground.FIELD_STUBBLE
	]
	var world: WorldData = _fixture.world
	for row: int in range(-2000, 2000, 20):
		var is_free: bool = true
		for step: int in ceili(length / 4.0) + 2:
			for side: float in [-4.0, 0.0, 4.0] as Array[float]:
				var place: Vector2 = Vector2(edge + 1.0 + step * 4.0, row + side)
				var slope: float = absf(world.height_at(place) - world.height_at(place + Vector2(4.0, 0.0))) / 4.0
				var tilt: float = absf(world.height_at(place) - world.height_at(place + Vector2(0.0, 4.0))) / 4.0
				is_free = is_free and maxf(slope, tilt) < STEEP and not world.is_occupied(place)
				is_free = is_free and world.ground_at(place) in OPEN
		if is_free:
			return row
	return NAN
