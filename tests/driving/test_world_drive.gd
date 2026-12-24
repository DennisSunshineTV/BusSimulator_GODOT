extends TestCase
## Stellt alle Busse in die echte Welt und fährt sie mit dem Autopiloten über die Straßen.

const _DRIVE_SECONDS: float = 75.0
const _GOAL: Vector2 = Vector2(-2404.0, 511.0)

static var _world: WorldData
static var _index: WorldIndex
static var _plots: PlotIndex
static var _materials: WorldMaterials

var _drive: BusDrive


func _setup(which: BusSpec.Id, start: int) -> void:
	if _world == null:
		_world = load(WorldData.PATH)
		_index = WorldIndex.create(_world)
		_plots = PlotIndex.new(_world, _index)
		await MaterialLibrary.shared().build(LoadProgress.new(), get_tree())
		_materials = WorldMaterials.new()
		_materials.create(_world)
	GameSession.bus = which
	GameSession.start = start
	_drive = BusDrive.new()
	_drive.mirror_environment = Environment.new()
	add_child(_drive)
	await _drive.prepare(_world, _index, _plots, _materials)
	_drive.driver.is_enabled = false
	await _wait_for_ground()


func _wait_for_ground() -> void:
	await check_eventually(_drive.is_ready_to_drive, 20.0, "Kollision geladen")


func _seconds(duration: float) -> void:
	for _step: int in roundi(duration * 120.0):
		await get_tree().physics_frame


## Name des ersten Bauwerks, das ein Wagenteil berührt; leer, wenn der Bus frei steht.
func _collision_place() -> String:
	for section: BusSection in _drive.bus.sections:
		for node: Node in section.find_children("*", "CollisionShape3D", true, false):
			var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
			query.shape = (node as CollisionShape3D).shape
			query.transform = (node as CollisionShape3D).global_transform
			query.collision_mask = 4
			var points: Array[Vector3] = section.get_world_3d().direct_space_state.collide_shape(query, 1)
			if not points.is_empty():
				return "%s bei %s" % [section.name, points[0].snappedf(0.1)]
	return ""


func test_every_bus_stands_clear_at_every_start() -> void:
	for which: int in BusSpec.KEYS.size():
		await _setup(which as BusSpec.Id, 0)
		var bus: Bus = _drive.bus
		for start: GameSession.StartPoint in GameSession.start_points():
			_drive.move_to_start(start)
			await _wait_for_ground()
			var before: Vector3 = bus.focus()
			await _seconds(3.0)
			var label: String = "%s, %s" % [bus.spec.display_name, start.title()]
			check(bus.focus().distance_to(before) < 0.25, "%s: bleibt stehen" % label)
			check(bus.speed < 0.02, "%s: in Ruhe" % label)
			var touched: String = _collision_place()
			check(touched.is_empty(), "%s: berührt %s" % [label, touched])
			for section: BusSection in bus.sections:
				check(section.global_basis.y.y > 0.99, "%s: %s steht aufrecht" % [label, section.name])
				for wheel: BusWheel in section.wheels:
					check(wheel.is_on_road, "%s: Rad von %s auf der Fahrbahn" % [label, section.name])
		_drive.free()


## Im Spiel haben die Bildebenen Grundstücke und Bodenhöhen längst berechnet, wenn der Bus
## eintrifft. Hier läuft die Zeit schneller als in Wirklichkeit.
func _survey(path: PackedVector3Array) -> void:
	var tiles: Array[Vector2i] = []
	var length: float = 0.0
	for index: int in range(1, path.size()):
		length += path[index].distance_to(path[index - 1])
		var tile: Vector2i = WorldStreamer.tile_of(Vector2(path[index].x, path[index].z))
		if length < _DRIVE_SECONDS * 14.0 and tile not in tiles:
			tiles.append(tile)
	var task: int = WorkerThreadPool.add_group_task(
		func(number: int) -> void:
			_plots.around(tiles[number])
			_index.ground_level(tiles[number]),
		tiles.size(), 4
	)
	WorkerThreadPool.wait_for_group_task_completion(task)


func test_every_bus_follows_the_road() -> void:
	for which: int in BusSpec.KEYS.size():
		await _setup(which as BusSpec.Id, 3)
		var bus: Bus = _drive.bus
		var heading: Vector3 = -bus.sections[0].global_basis.z
		var path: PackedVector3Array = RouteFinder.new(_index).find(
			Vector2(bus.focus().x, bus.focus().z), Vector2(heading.x, heading.z), _GOAL
		)
		check(path.size() > 1000, "Weg nach Ochtendung gefunden (%d Punkte)" % path.size())
		_survey(path)
		var pilot: Autopilot = Autopilot.new(bus, path)
		pilot.target_speed = 12.0
		var off_road: PackedStringArray = []
		var roll: float = 0.0
		var touched: String = ""
		for _step: int in roundi(_DRIVE_SECONDS * 10.0):
			pilot.steer()
			await _seconds(0.1)
			for section: BusSection in bus.sections:
				roll = maxf(roll, rad_to_deg(absf(asin(section.global_basis.x.y))))
				for wheel: BusWheel in section.wheels:
					if not wheel.is_on_road:
						var place: Vector3 = section.global_position
						off_road.append("(%.0f, %.0f)" % [place.x, place.z])
			if touched.is_empty():
				touched = _collision_place()
		var label: String = bus.spec.display_name
		check(bus.odometer > 500.0, "%s: %.0f m gefahren" % [label, bus.odometer])
		check(pilot.worst_offset < 1.2, "%s: %.2f m neben der Linie" % [label, pilot.worst_offset])
		# In engen Einmündungen darf ein Hinterrad kurz über die Ecke rollen.
		check(off_road.size() <= 3, "%s: Räder neben der Fahrbahn bei %s" % [label, ", ".join(off_road)])
		check(touched.is_empty(), "%s: berührt %s" % [label, touched])
		check(roll < 7.0, "%s: Seitenneigung %.1f°" % [label, roll])
		_drive.free()


func test_reset_returns_a_lost_bus_to_the_road() -> void:
	await _setup(BusSpec.Id.ARTICULATED, 0)
	var bus: Bus = _drive.bus
	for section: BusSection in bus.sections:
		section.global_position += Vector3(6.0, -30.0, 6.0)
	await _seconds(0.5)
	await _wait_for_ground()
	await _seconds(2.0)
	for section: BusSection in bus.sections:
		check(section.global_basis.y.y > 0.99, "%s steht aufrecht" % section.name)
		for wheel: BusWheel in section.wheels:
			check(wheel.is_on_road, "Rad von %s auf der Fahrbahn" % section.name)
	_drive.free()
