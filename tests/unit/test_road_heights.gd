extends TestCase
## Höhenverlauf der Straßen: Brücken, Einmündungen, Straßen nebeneinander und ausgerundete Kuppen.

const _MOTORWAY: WorldTypes.RoadClass = WorldTypes.RoadClass.MOTORWAY
const _LINK: WorldTypes.RoadClass = WorldTypes.RoadClass.LINK
const _MAIN: WorldTypes.RoadClass = WorldTypes.RoadClass.MAIN
const _MINOR: WorldTypes.RoadClass = WorldTypes.RoadClass.MINOR
const _LOCAL: WorldTypes.RoadClass = WorldTypes.RoadClass.LOCAL
const _TRACK: WorldTypes.RoadClass = WorldTypes.RoadClass.TRACK
const _PATH: WorldTypes.RoadClass = WorldTypes.RoadClass.PATH
const _STEPS: WorldTypes.RoadClass = WorldTypes.RoadClass.STEPS


## Hauptstraße nach Osten mit einer Talbrücke von [param from] bis [param to].
func _over_a_valley(profile: RoadProfile, ground: Callable, from: float, to: float) -> PackedInt32Array:
	var before: PackedInt32Array = RoadFixture.lay(
		profile, RoadFixture.straight(_MAIN, Vector3.ZERO, Vector3(from, 0, 0)), ground
	)
	var bridge: RoadSegment = RoadFixture.straight(_MAIN, Vector3(from, 0, 0), Vector3(to, 0, 0))
	bridge.bridge = true
	var over: PackedInt32Array = RoadFixture.lay(profile, bridge, ground, before[-1])
	RoadFixture.lay(
		profile, RoadFixture.straight(_MAIN, Vector3(to, 0, 0), Vector3(300, 0, 0)), ground, over[-1]
	)
	return over


func test_bridges_run_straight_over_a_valley() -> void:
	var profile: RoadProfile = RoadProfile.new()
	var valley: Callable = func(place: Vector2) -> float:
		return -15.0 if place.x > 95.0 and place.x < 205.0 else 0.0
	var over: PackedInt32Array = _over_a_valley(profile, valley, 90.0, 210.0)
	# Auf der Brücke zweigt eine Rampe ab und endet weit darüber hinaus auf dem Boden.
	var ramp: RoadSegment = RoadFixture.straight(_LINK, Vector3(150, 0, 0), Vector3(260, 0, 60))
	ramp.bridge = true
	RoadFixture.lay(profile, ramp, valley, over[12])
	profile.solve([])
	for height: float in profile.heights:
		if absf(height) > 1.5:
			check(false, "Höhe %.1f m statt etwa 0" % height)
			return
	check(true, "Brücke bleibt oben")


func test_the_lesser_road_gives_way_at_crossings() -> void:
	var flat: Callable = func(_place: Vector2) -> float: return 0.0
	var profile: RoadProfile = RoadProfile.new()
	var main: RoadSegment = RoadFixture.straight(_MAIN, Vector3(-300, 0, 0), Vector3(300, 0, 0))
	var track: RoadSegment = RoadFixture.straight(_TRACK, Vector3(0, 0, -300), Vector3(0, 0, 300))
	var upper: PackedInt32Array = RoadFixture.lay(profile, main, flat)
	var lower: PackedInt32Array = RoadFixture.lay(profile, track, flat)
	var middle: int = floori(upper.size() * 0.5)
	var crossing: RoadProfile.Crossing = RoadProfile.Crossing.new(
		[upper[middle - 1], upper[middle]], [lower[middle - 1], lower[middle]], 4.0
	)
	crossing.share_by_rank(main.rank(), track.rank())
	profile.solve([crossing])
	var top: float = profile.heights[upper[middle]]
	var bottom: float = profile.heights[lower[middle]]
	check(top - bottom > 3.6, "Lichte Höhe %.1f m" % (top - bottom))
	check(top < 1.2 and bottom < -2.4, "Hauptstraße %+.1f m, Feldweg %+.1f m" % [top, bottom])


## Ein Steg führt über eine Treppe, die gleich daneben an ihm beginnt. Dafür sinkt nicht das Tal.
func test_steps_beside_a_footbridge_stay_where_they_are() -> void:
	var flat: Callable = func(_place: Vector2) -> float: return 0.0
	var profile: RoadProfile = RoadProfile.new()
	var bridge: RoadSegment = RoadFixture.straight(_PATH, Vector3(-60, 0, 0), Vector3(60, 0, 0), 4.0)
	var upper: PackedInt32Array = RoadFixture.lay(profile, bridge, flat)
	var steps: RoadSegment = RoadFixture.road(
		_STEPS, [Vector3(4, 0, 0), Vector3(5, 0, 3), Vector3(1, 0, 3), Vector3(1, 0, -4), Vector3(1, 0, -40)]
	)
	var lower: PackedInt32Array = RoadFixture.lay(profile, steps, flat, upper[16])
	profile.solve([RoadProfile.Crossing.new([upper[15], upper[16]], [lower[2], lower[3]], 4.0)])
	for height: float in profile.heights:
		if absf(height) > 1.0:
			check(false, "Höhe %.1f m statt etwa 0" % height)
			return
	check(true, "Steg und Treppe bleiben am Boden")


func test_steep_ground_does_not_make_steep_roads() -> void:
	var cliff: Callable = func(place: Vector2) -> float: return 0.0 if place.x < 100.0 else 9.0
	var profile: RoadProfile = RoadProfile.new()
	var road: RoadSegment = RoadFixture.straight(_LOCAL, Vector3.ZERO, Vector3(200, 0, 0))
	road.in_town = true
	var samples: PackedInt32Array = RoadFixture.lay(profile, road, cliff)
	profile.solve([])
	var steepest: float = 0.0
	for index: int in range(1, samples.size()):
		steepest = maxf(steepest, (profile.heights[samples[index]] - profile.heights[samples[index - 1]]) / 5.0)
	check(steepest < 0.18, "Größte Steigung %.0f %%" % (steepest * 100.0))
	check(profile.heights[samples[-1]] > 7.0, "Oben angekommen")


## Eine spitz abzweigende Straße liegt neben der Hauptstraße erst in deren Ebene.
func test_a_side_road_starts_level_with_the_main_road() -> void:
	var hill: Callable = func(place: Vector2) -> float: return maxf(place.y - 6.0, 0.0) * 0.25
	var profile: RoadProfile = RoadProfile.new()
	var main: RoadSegment = RoadFixture.straight(_MAIN, Vector3(-150, 0, 0), Vector3(150, 0, 0))
	var along: PackedInt32Array = RoadFixture.lay(profile, main, hill)
	var side: RoadSegment = RoadFixture.straight(_MINOR, Vector3.ZERO, Vector3(120, 0, 90))
	var up: PackedInt32Array = RoadFixture.lay(profile, side, hill, along[30])
	profile.solve([])
	var climb: float = 0.0
	for index: int in range(1, up.size()):
		var beside: float = side.points[index].z
		var height: float = profile.heights[up[index]]
		if beside < 6.0:
			check(absf(height) < 0.25, "%.1f m daneben: %+.2f m" % [beside, height])
		climb = maxf(climb, (height - profile.heights[up[index - 1]]) / 5.0)
	check(climb < 0.16, "Rampe steigt mit höchstens %.0f %%" % (climb * 100.0))


## Gleich hinter der Einmündung gabelt sich die Straße. Auch dahinter beginnt die Steigung sacht.
func test_the_level_area_ends_smoothly_behind_a_fork() -> void:
	var hill: Callable = func(place: Vector2) -> float: return maxf(place.y - 6.0, 0.0) * 0.3
	var profile: RoadProfile = RoadProfile.new()
	var main: RoadSegment = RoadFixture.straight(_MAIN, Vector3(-150, 0, 0), Vector3(150, 0, 0))
	var along: PackedInt32Array = RoadFixture.lay(profile, main, hill)
	var side: RoadSegment = RoadFixture.straight(_LOCAL, Vector3.ZERO, Vector3(0, 0, 8), 2.0)
	var up: PackedInt32Array = RoadFixture.lay(profile, side, hill, along[30])
	var ways: Array[PackedInt32Array] = []
	for target: Vector3 in [Vector3(-60, 0, 60), Vector3(60, 0, 60)] as Array[Vector3]:
		var arm: RoadSegment = RoadFixture.straight(_LOCAL, Vector3(0, 0, 8), target, 2.0)
		ways.append(up + RoadFixture.lay(profile, arm, hill, up[-1]).slice(1))
	profile.solve([])
	var fork: float = profile.heights[up[-1]]
	check(absf(fork) < 0.2, "Gabelung auf Straßenhöhe (%+.2f m)" % fork)
	for way: PackedInt32Array in ways:
		var kink: float = RoadFixture.sharpest_kink(profile, way)
		check(kink < 0.06, "Größter Knick %.1f %%" % (kink * 100.0))


## Ein Fußweg verbindet zwei Straßen am Hang. Er überwindet den Höhenunterschied, nicht die Straßen.
func test_a_footpath_does_not_drag_the_road_above() -> void:
	var terrace: Callable = func(place: Vector2) -> float: return clampf((place.y - 10.0) * 0.4, 0.0, 8.0)
	var profile: RoadProfile = RoadProfile.new()
	var below: PackedInt32Array = RoadFixture.lay(
		profile, RoadFixture.straight(_MINOR, Vector3(-100, 0, 0), Vector3(100, 0, 0)), terrace
	)
	var above: PackedInt32Array = RoadFixture.lay(
		profile, RoadFixture.straight(_LOCAL, Vector3(-100, 0, 34), Vector3(100, 0, 34)), terrace
	)
	var path: RoadSegment = RoadFixture.straight(_PATH, Vector3.ZERO, Vector3(0, 0, 34), 2.0)
	path.width = 1.6
	RoadFixture.lay(profile, path, terrace, below[20], above[20])
	profile.solve([])
	check(absf(profile.heights[below[20]]) < 0.3, "Untere Straße bei %+.2f m" % profile.heights[below[20]])
	check(profile.heights[above[20]] > 7.7, "Obere Straße bei %.2f von 8 m" % profile.heights[above[20]])
	var kink: float = RoadFixture.sharpest_kink(profile, above)
	check(kink < 0.02, "Obere Straße ohne Knick (%.1f %%)" % (kink * 100.0))


## Zwei Fahrbahnen liegen dicht nebeneinander am Hang, ihre Stützpunkte versetzt.
func test_carriageways_side_by_side_have_no_waves() -> void:
	var slope: Callable = func(place: Vector2) -> float: return place.x * 0.05 + clampf(place.y, 0.0, 12.0) * 0.1
	var profile: RoadProfile = RoadProfile.new()
	var lanes: Array[PackedInt32Array] = []
	for road: RoadSegment in [
		RoadFixture.straight(_MOTORWAY, Vector3(-300, 0, 0), Vector3(300, 0, 0)),
		RoadFixture.straight(_MOTORWAY, Vector3(301, 0, 12.4), Vector3(-298, 0, 12.4), 3.0),
	] as Array[RoadSegment]:
		road.width = 11.0
		lanes.append(RoadFixture.lay(profile, road, slope))
	profile.solve([])
	for samples: PackedInt32Array in lanes:
		var kink: float = RoadFixture.sharpest_kink(profile, samples)
		check(kink < 0.004, "Größter Knick %.2f %%" % (kink * 100.0))
	for number: int in range(20, 100, 10):
		var place: float = profile.positions[lanes[0][number]].x
		var other: int = lanes[1][roundi((301.0 - place) / 599.0 * (lanes[1].size() - 1))]
		var level: float = profile.heights[other] + (place - profile.positions[other].x) * 0.05
		check_near(profile.heights[lanes[0][number]], level, 0.12, "Gleiche Höhe bei %.0f m" % place)


## Eine Auffahrt bleibt neben der Autobahn auf deren Höhe, auch wenn diese über eine Kuppe führt.
func test_a_ramp_glides_onto_the_motorway() -> void:
	var crest: Callable = func(place: Vector2) -> float:
		return -absf(place.x) * 0.03 + clampf(place.y - 8.0, 0.0, 30.0) * 0.2
	var profile: RoadProfile = RoadProfile.new()
	var motorway: RoadSegment = RoadFixture.straight(_MOTORWAY, Vector3(-300, 0, 0), Vector3(300, 0, 0))
	motorway.width = 11.0
	var along: PackedInt32Array = RoadFixture.lay(profile, motorway, crest)
	# Erst dicht daneben, dann in flachem Winkel davon.
	var line: PackedVector3Array = RoadFixture.line(Vector3(-90, 0, 0), Vector3(-70, 0, 5.8))
	line.append_array(RoadFixture.line(Vector3(-65, 0, 6), Vector3(60, 0, 9)))
	line.append_array(RoadFixture.line(Vector3(65, 0, 9.5), Vector3(200, 0, 40)))
	var ramp: RoadSegment = RoadFixture.road(_LINK, line)
	ramp.width = 5.5
	var beside: PackedInt32Array = RoadFixture.lay(profile, ramp, crest, along[42])
	profile.solve([])
	var steepest: float = 0.0
	for index: int in range(1, beside.size()):
		var place: Vector2 = profile.positions[beside[index]]
		var step: int = clampi(floori((place.x + 300.0) / 5.0), 0, along.size() - 2)
		var level: float = lerpf(
			profile.heights[along[step]], profile.heights[along[step + 1]], (place.x + 300.0) / 5.0 - step
		)
		var gap: float = place.y - 5.5 - 2.75
		var difference: float = profile.heights[beside[index]] - level
		if gap < 1.0:
			check(absf(difference) < 0.03, "Lücke %.1f m: %+.2f m neben der Autobahn" % [gap, difference])
		elif gap < 2.8:
			check(absf(difference) < 0.6, "Lücke %.1f m: %+.2f m neben der Autobahn" % [gap, difference])
		steepest = maxf(steepest, absf(profile.heights[beside[index]] - profile.heights[beside[index - 1]]) / 5.0)
	check(steepest < 0.09, "Auffahrt steigt mit höchstens %.0f %%" % (steepest * 100.0))


## Ein Radweg neben der Straße macht deren Einschnitt mit, unter einer Talbrücke bleibt er im Tal.
func test_a_path_keeps_to_the_road_beside_it() -> void:
	var bank: Callable = func(place: Vector2) -> float: return 2.0 if place.y > 3.5 else 0.0
	var profile: RoadProfile = RoadProfile.new()
	RoadFixture.lay(profile, RoadFixture.straight(_MINOR, Vector3.ZERO, Vector3(200, 0, 0)), bank)
	var path: RoadSegment = RoadFixture.straight(_PATH, Vector3(20, 0, 4), Vector3(180, 0, 4))
	path.width = 1.6
	var beside: PackedInt32Array = RoadFixture.lay(profile, path, bank)
	profile.solve([])
	for sample: int in beside:
		if absf(profile.heights[sample]) > 0.1:
			check(false, "Radweg liegt %.1f m über der Straße" % profile.heights[sample])
			return
	check(true, "Radweg auf Straßenhöhe")

	var valley: Callable = func(place: Vector2) -> float:
		return -12.0 if place.x > 60.0 and place.x < 240.0 else 0.0
	var gorge: RoadProfile = RoadProfile.new()
	var over: PackedInt32Array = _over_a_valley(gorge, valley, 55.0, 245.0)
	var below: PackedInt32Array = RoadFixture.lay(
		gorge, RoadFixture.straight(_TRACK, Vector3(80, 0, 6), Vector3(220, 0, 6)), valley
	)
	gorge.solve([])
	check(gorge.heights[below[14]] < -11.0, "Feldweg im Tal: %.1f m" % gorge.heights[below[14]])
	check(gorge.heights[over[19]] > -1.0, "Brücke daneben: %.1f m" % gorge.heights[over[19]])


## Wo die Steigung zwischen zwei Stützpunkten umschlägt, läuft die Fahrbahn über einen Bogen.
func test_crests_and_dips_are_rounded() -> void:
	for height: float in [1.2, -1.2] as Array[float]:
		var road: RoadGeometry = RoadGeometry.create(RoadFixture.road(
			_LOCAL, [Vector3.ZERO, Vector3(10, height, 0), Vector3(20, 0, 0), Vector3(20.5, 0, 0)]
		))
		check_equal(road.points[0], Vector3.ZERO, "Anfang bleibt")
		check_near(road.points[-1].distance_to(Vector3(20.5, 0, 0)), 0.0, 0.001, "Ende bleibt")
		var slope: float = NAN
		var highest: float = 0.0
		for index: int in range(1, road.points.size()):
			var step: Vector3 = road.points[index] - road.points[index - 1]
			var next: float = step.y / Vector2(step.x, step.z).length()
			if not is_nan(slope):
				check(absf(next - slope) < 0.045, "Knick von %.1f %%" % (absf(next - slope) * 100.0))
			slope = next
			highest = maxf(highest, absf(road.points[index].y))
		check(highest > 0.8 and highest < 1.1, "Kuppe bei %.2f m statt 1,2" % highest)


## Auf allen befahrbaren Straßen der Welt fährt der Bus ohne Stoß.
func test_the_whole_network_runs_calmly() -> void:
	var world: WorldData = load(WorldData.PATH)
	var index: WorldIndex = WorldIndex.create(world)
	for geometry: RoadGeometry in index.geometries:
		if not geometry.segment.is_drivable():
			continue
		var limit: float = 0.01 if geometry.segment.road_class == _MOTORWAY else 0.045
		var slope: float = NAN
		for number: int in range(1, geometry.points.size()):
			var step: Vector3 = geometry.points[number] - geometry.points[number - 1]
			var next: float = step.y / maxf(Vector2(step.x, step.z).length(), 0.05)
			if not is_nan(slope) and absf(next - slope) > limit:
				check(false, "%s: Knick von %.1f %% bei %s" % [
					geometry.segment.name, absf(next - slope) * 100.0, geometry.points[number]
				])
			slope = next
	check(true, "Alle Straßen geprüft")
