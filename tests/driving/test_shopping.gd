extends WalkCase
## Alle Läden der Spielwelt sind durch ihre Tür zu betreten.

## Der Testlauf teilt nicht die Datei, sondern die Läden auf: [code]--share=2/8[/code] ist das zweite Achtel.
const SPLITS_ITSELF: bool = true
## Läden eines Streifens dieser Breite folgen aufeinander, damit die Kacheln geladen bleiben.
const _STRIP: float = 400.0


## Von der Straße durch die Tür bis in den Laden und zurück, mit echter Kollision.
func test_every_shop_opens_its_door() -> void:
	await _setup(BusSpec.Id.SOLO, GameSession.start_points()[0])
	await _toggle()
	var shops: Array[BuildingData] = _own_shops()
	for building: BuildingData in shops:
		await _visit(building)
	check(shops.size() > 30, "%d Läden besucht" % shops.size())
	check(not _outing().interiors.is_inside, "Am Ende wieder draußen")
	_drive.free()


## Der Anteil dieses Testlaufs an allen Läden, nach Lage geordnet.
func _own_shops() -> Array[BuildingData]:
	var all: Array[BuildingData] = _fixture.world.buildings.filter(InteriorPlan.is_enterable)
	all.sort_custom(func(a: BuildingData, b: BuildingData) -> bool: return _rank(a) < _rank(b))
	return own_share(all)


func _rank(building: BuildingData) -> float:
	var place: Vector2 = building.bounds.get_center()
	return floorf(place.x / _STRIP) * 100000.0 + place.y


func _visit(building: BuildingData) -> void:
	var title: String = building.sign_text()
	var plan: InteriorPlan = InteriorPlan.create(building, _fixture.world, _fixture.index)
	var stage: InteriorStage = _outing().interiors
	var body: WalkerBody = _outing().body
	var ahead: float = 1.2 if plan.threshold > -0.08 else 0.6
	if plan.steps_go_sideways:
		ahead = minf(ahead, plan.landing_depth * 0.5)
	var outside: Vector3 = plan.frame * Vector3(0.0, 0.05, ahead)
	body.place(outside)
	# Räume entstehen in Threads, also zählt hier die echte Zeit und nicht die der Fahrt.
	var deadline: int = Time.get_ticks_msec() + 40000
	while Time.get_ticks_msec() < deadline:
		body.place(outside)
		await get_tree().physics_frame
		var is_open: bool = stage.current != null and stage.current.plan.building == building
		if is_open and _drive.is_ground_firm():
			break
	check(_drive.is_ground_firm(), "%s: Boden geladen" % title)
	if stage.current == null or stage.current.plan.building != building:
		check(false, "%s: Raum entsteht" % title)
		return
	await _seconds(0.4)
	# Nach dem Ortswechsel laden Nachbarkacheln nach; so lange steht der Fahrer still.
	while not _drive.is_ground_firm() and Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
	var is_in: bool = await _walk_to(plan.frame * Vector3(0.0, 0.0, -1.3), 5.0)
	await _seconds(0.1)
	check(is_in and stage.is_inside, "%s: Fahrer kommt hinein" % title)
	check_near(body.global_position.y, plan.frame.origin.y, 0.1, "%s: Fahrer steht auf dem Boden" % title)
	var is_back: bool = await _walk_to(plan.frame * Vector3(0.0, 0.0, 0.6), 5.0)
	await _seconds(0.1)
	check(is_back and not stage.is_inside, "%s: Fahrer kommt hinaus" % title)
	if plan.threshold < -0.5:
		await _climb(plan, title)


## Treppe hinab und wieder hinauf.
func _climb(plan: InteriorPlan, title: String) -> void:
	var run: float = ceilf(-plan.threshold / 0.17) * 0.3 + 0.6
	var top: Vector3 = Vector3(0.0, 0.0, minf(0.6, plan.landing_depth * 0.5))
	var foot: Vector3 = Vector3(0.0, plan.threshold, 1.0 + run)
	if plan.steps_go_sideways:
		foot = Vector3((plan.door.width() * 0.5 + 0.25 + run) * plan.steps_side, plan.threshold, top.z)
	# Steht etwas davor, etwa ein Haltestellenmast, geht es daran vorbei.
	var is_down: bool = await _walk_to(plan.frame * foot, 6.0)
	for side: float in [-0.7, 0.7] as Array[float]:
		if not is_down:
			await _walk_to(plan.frame * (top + Vector3(side, 0.0, 0.4)), 2.0)
			is_down = await _walk_to(plan.frame * (foot + Vector3(side, 0.0, 0.0)), 4.0)
	var body: WalkerBody = _outing().body
	var place: Vector3 = body.global_position + Vector3.UP
	var hit: Dictionary = body.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(place, place + Vector3.DOWN * 6.0, 1 | 2)
	)
	check(is_down and not hit.is_empty(), "%s: Treppe hinab" % title)
	if not hit.is_empty():
		var ground: Vector3 = hit["position"]
		check_near(body.global_position.y, ground.y, 0.3, "%s: unten auf dem Boden" % title)
	var is_up: bool = await _walk_to(plan.frame * top, 8.0)
	check(is_up, "%s: Treppe hinauf" % title)
	check_near(_outing().body.global_position.y, plan.frame.origin.y, 0.12, "%s: Podest" % title)
