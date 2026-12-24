extends TestCase
## Menschen: Körperbau, Bewegungen, Wege im Bus und Warteplätze an den Haltestellen.

const _MILD: float = 14.0


func _rig(number: int) -> PersonRig:
	return PersonRig.create(PersonShape.create(number, _MILD))


## Lage eines Gelenks über alle Knochen von der Hüfte aus.
static func _joint(pose: PersonPose, bone: int) -> Transform3D:
	if bone == 0:
		return Transform3D(Basis(pose.turns[0]), pose.hips)
	return _joint(pose, PersonRig.PARENTS[bone]) * Transform3D(Basis(pose.turns[bone]), pose.rig.offset_of(bone))


func test_people_differ_and_repeat() -> void:
	var heights: PackedFloat32Array = []
	var children: int = 0
	for number: int in 200:
		var shape: PersonShape = PersonShape.create(number, _MILD)
		var again: PersonShape = PersonShape.create(number, _MILD)
		check(shape.height == again.height and shape.top_color == again.top_color, "Nr. %d bleibt gleich" % number)
		if shape.age == PersonShape.Age.CHILD:
			children += 1
		else:
			heights.append(shape.height)
		check(shape.height > 1.0 and shape.height < 2.05, "Größe %.2f m" % shape.height)
	heights.sort()
	check(heights[-1] - heights[0] > 0.3, "Verschiedene Größen: %.2f bis %.2f m" % [heights[0], heights[-1]])
	check(children > 3 and children < 60, "%d Kinder unter 200" % children)


func test_clothes_follow_the_temperature() -> void:
	var short: Array[int] = [0, 0]
	for number: int in 150:
		for season: int in 2:
			var shape: PersonShape = PersonShape.create(number, 29.0 if season == 0 else -4.0)
			if shape.is_sleeve_short() or shape.bottom == PersonShape.Bottom.SHORTS:
				short[season] += 1
	check(short[0] > 90, "Im Sommer %d von 150 kurz gekleidet" % short[0])
	check_equal(short[1], 0, "Im Winter niemand")


func test_bodies_are_closed_and_in_proportion() -> void:
	for number: int in [3, 11, 24, 57] as Array[int]:
		var model: PersonModel = PersonModel.build(number, _MILD)
		var bounds: AABB = model.mesh.get_aabb()
		check_near(bounds.position.y, 0.0, 0.03, "Nr. %d steht auf dem Boden" % number)
		check_near(bounds.end.y, model.shape.height, 0.14, "Nr. %d ist so groß wie geplant" % number)
		check(bounds.size.x < model.shape.height * 0.55, "Nr. %d: %.2f m breit" % [number, bounds.size.x])
		for surface: int in model.mesh.get_surface_count():
			var weights: PackedFloat32Array = model.mesh.surface_get_arrays(surface)[Mesh.ARRAY_WEIGHTS]
			for at: int in range(0, weights.size(), 4):
				var sum: float = weights[at] + weights[at + 1] + weights[at + 2] + weights[at + 3]
				if absf(sum - 1.0) > 0.01:
					check(false, "Nr. %d: Gewichte ergeben %.2f" % [number, sum])
					break


## Beim Gehen bleibt der aufgesetzte Fuß am Boden stehen, statt zu gleiten.
func test_feet_do_not_slide() -> void:
	const FROM: float = 0.14
	const TO: float = 0.34
	for number: int in 12:
		var rig: PersonRig = _rig(number)
		for pace: float in [1.0, 0.4] as Array[float]:
			var walk: WalkCycle = WalkCycle.create(rig, pace)
			var pose: PersonPose = PersonPose.create(rig)
			walk.shape(pose, FROM * walk.seconds)
			var before: Vector3 = _joint(pose, PersonRig.Bone.FOOT_L).origin
			walk.shape(pose, TO * walk.seconds)
			var after: Vector3 = _joint(pose, PersonRig.Bone.FOOT_L).origin
			var travelled: float = walk.speed * walk.seconds * (TO - FROM)
			check_near(after.z - before.z, travelled, 0.015, "Nr. %d gleitet nicht" % number)
			check_near(after.y, rig.ankle, 0.015, "Nr. %d: Fuß am Boden" % number)
			var other: float = _joint(pose, PersonRig.Bone.FOOT_R).origin.y
			check(other > rig.ankle, "Nr. %d hebt das andere Bein" % number)


func test_loops_close_and_actions_connect() -> void:
	var clips: PersonClips = PersonClips.build(_rig(7))
	for clip: StringName in clips.library.get_animation_list():
		var animation: Animation = clips.library.get_animation(clip)
		if animation.loop_mode != Animation.LOOP_LINEAR:
			continue
		for track: int in range(1, animation.get_track_count()):
			var last: int = animation.track_get_key_count(track) - 1
			var from: Quaternion = animation.track_get_key_value(track, 0)
			var to: Quaternion = animation.track_get_key_value(track, last)
			check(from.angle_to(to) < 0.01, "%s schließt sich" % clip)
	var down: Animation = clips.library.get_animation(PersonClips.SIT_DOWN)
	var sit: Animation = clips.library.get_animation(PersonClips.SIT)
	var seated: Vector3 = down.position_track_interpolate(0, down.length)
	check(seated.distance_to(sit.position_track_interpolate(0, 0.0)) < 0.03, "Nach dem Hinsetzen sitzt man")
	var up: Animation = clips.library.get_animation(PersonClips.STAND_UP)
	check(up.position_track_interpolate(0, 0.0).distance_to(seated) < 0.01, "Aufstehen beginnt im Sitzen")


## Wer steht, hat die Hand an der Halteschlaufe.
func test_standing_people_reach_the_strap() -> void:
	var held: int = 0
	for number: int in 30:
		var shape: PersonShape = PersonShape.create(number, _MILD)
		if not PersonClips.holds_strap(shape):
			continue
		held += 1
		var person: Person = Person.create(PersonModel.build(number, _MILD))
		add_child(person)
		person.play(PersonClips.HOLD, 0.0)
		person.animate(0.1, 0.0, true)
		var skeleton: Skeleton3D = person.get_node(PersonClips.SKELETON)
		var fingers: Vector3 = skeleton.get_bone_global_pose(PersonRig.Bone.FINGERS_R).origin
		check(absf(fingers.y - PersonClips.STRAP_HEIGHT) < 0.16, "Nr. %d greift auf %.2f m" % [number, fingers.y])
		person.free()
		if held == 6:
			return


func test_every_seat_can_be_reached() -> void:
	const NARROWEST: float = 0.5
	for key: int in BusSpec.KEYS.size():
		var spec: BusSpec = BusSpec.create(key as BusSpec.Id)
		var map: CabinMap = CabinMap.create(spec)
		var rig: PersonRig = _rig(5)
		check(map.free_seats() >= 22, "%s: %d Sitze" % [spec.display_name, map.free_seats()])
		check_equal(map.places.any(func(place: CabinMap.Place) -> bool: return not place.is_seat), not map.is_coach(),
			"%s: Stehplätze" % spec.display_name)
		for place: CabinMap.Place in map.places:
			var ways: Array[CabinMap.Stretch] = map.way_to_place(place, rig)
			check_equal(ways[0].section, 0, "Weg beginnt vorn")
			check_equal(ways[-1].section, place.section, "Weg endet im richtigen Wagenteil")
			for number: int in ways.size():
				check(number == 0 or absi(ways[number].section - ways[number - 1].section) == 1, "Wagenteile der Reihe nach")
				for point: Vector3 in ways[number].points:
					check(absf(point.x) < NARROWEST, "%s: Weg im Gang (%.2f m)" % [spec.display_name, point.x])
			check(map.aisle_point(place, rig).distance_to(ways[-1].points[-1]) < 0.01, "Weg endet am Platz")
		for door: int in spec.doors.size():
			var out: Array[CabinMap.Stretch] = map.way_to_door(spec.segments.size() - 1, spec.length - 2.0, door)
			check_equal(out[-1].section, map.section_of(spec.doors[door].station), "Weg endet an der Tür")


## Beim Aussteigen muss niemand über einen Sitznachbarn steigen, der noch weiterfährt.
func test_nobody_is_boxed_in() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 12
	var map: CabinMap = CabinMap.create(BusSpec.create(BusSpec.Id.SOLO))
	var seated: int = 0
	for number: int in 60:
		var rider: Rider = Rider.new()
		rider.number = number
		rider.to = random.randi_range(1, 9)
		var place: CabinMap.Place = map.find_place(rider, PersonShape.create(number, _MILD), random)
		if place == null:
			continue
		check(place.rider == null, "Platz %d war frei" % number)
		place.rider = rider
		seated += 1
	check(seated >= 24, "%d Fahrgäste untergebracht" % seated)
	for place: CabinMap.Place in map.places:
		if place.rider != null and place.beside != null and place.beside.rider != null:
			check(place.beside.rider.to <= place.rider.to, "Am Gang steigt zuerst aus")


func test_walkers_arrive_where_they_should() -> void:
	var frame: Node3D = Node3D.new()
	add_child(frame)
	var person: Person = Person.create(PersonModel.build(9, _MILD))
	frame.add_child(person)
	var walker: Walker = Walker.new(person)
	var leg: Walker.Leg = Walker.Leg.new(frame, [Vector3(0, 0, -4), Vector3(3, 0, -4)], 1.3)
	walker.go([leg], PI * 0.5)
	var elapsed: float = 0.0
	var fastest: float = 0.0
	while not walker.has_arrived() and elapsed < 20.0:
		var before: Vector3 = person.position
		walker.step(0.02)
		fastest = maxf(fastest, person.position.distance_to(before) / 0.02)
		elapsed += 0.02
	check(person.position.distance_to(Vector3(3, 0, -4)) < 0.02, "Angekommen bei %s" % person.position)
	check(absf(angle_difference(person.rotation.y, PI * 0.5)) < 0.07, "Blickt in die gewünschte Richtung")
	check(elapsed > 5.0 and elapsed < 9.0, "Dauer %.1f s" % elapsed)
	check(fastest < 1.4, "Nie schneller als %.2f m/s" % fastest)
	frame.free()


## An jeder Haltestelle der Linien warten die Fahrgäste auf dem Gehweg und nicht ineinander.
func test_waiting_people_stand_on_the_platform() -> void:
	var world: WorldData = load(WorldData.PATH)
	var index: WorldIndex = WorldIndex.create(world)
	var visited: Dictionary[int, bool] = {}
	var crowded: int = 0
	for route: LineRoute in LineNetwork.shared().routes:
		for stop: LineStop in route.stops:
			if visited.has(stop.number):
				continue
			visited[stop.number] = true
			var platform: StopPlatform = StopPlatform.create(world.bus_stops[stop.number], index)
			check(platform != null, "%s hat einen Bussteig" % stop.name)
			if platform == null:
				continue
			var area: WaitingArea = WaitingArea.create(platform, index, 5)
			var points: PackedVector3Array = []
			for number: int in 5:
				var spot: WaitingArea.Spot = area.take_spot(PersonShape.create(number, _MILD), false)
				var beyond: float = area._along_beyond(spot.point).y
				check(beyond > 0.3 and beyond < platform.width + 1.6, "%s: %.2f m hinter dem Bordstein" % [stop.name, beyond])
				for other: Vector3 in points:
					if other.distance_to(spot.point) < 0.45:
						crowded += 1
				points.append(spot.point)
	check(visited.size() > 25, "%d Haltestellen" % visited.size())
	check(crowded <= 4, "%d Paare stehen zu dicht" % crowded)
