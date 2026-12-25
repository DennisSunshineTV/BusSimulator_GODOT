class_name WorldFixture
extends RefCounted
## Spielwelt für Fahrtests; wird einmal geladen und dann geteilt.

static var _shared: WorldFixture

var world: WorldData
var index: WorldIndex
var plots: PlotIndex
var materials: WorldMaterials


static func shared(tree: SceneTree) -> WorldFixture:
	if _shared == null:
		var fixture: WorldFixture = WorldFixture.new()
		fixture.world = load(WorldData.PATH)
		fixture.index = WorldIndex.create(fixture.world)
		fixture.plots = fixture.index.plots
		await MaterialLibrary.shared().build(LoadProgress.new(), tree)
		fixture.materials = WorldMaterials.new()
		fixture.materials.create(fixture.world)
		_shared = fixture
	return _shared


## Bereitet eine Fahrt in der echten Welt vor; die Bedienung bleibt frei für den Autopiloten.
func create_drive(parent: Node) -> BusDrive:
	await SoundLibrary.build(BusDrive.needed_sounds(), parent.get_tree())
	var drive: BusDrive = BusDrive.new()
	drive.mirror_environment = Environment.new()
	parent.add_child(drive)
	await drive.prepare(world, index, plots, materials)
	drive.driver.is_enabled = false
	return drive


## Im Spiel haben die Bildebenen Grundstücke und Bodenhöhen längst berechnet, wenn der Bus
## eintrifft. In Tests läuft die Zeit schneller als in Wirklichkeit.
func survey(path: PackedVector3Array, reach: float) -> void:
	var tiles: Array[Vector2i] = []
	var length: float = 0.0
	for number: int in range(1, path.size()):
		length += path[number].distance_to(path[number - 1])
		var tile: Vector2i = WorldStreamer.tile_of(Vector2(path[number].x, path[number].z))
		if length < reach and tile not in tiles:
			tiles.append(tile)
	var task: int = WorkerThreadPool.add_group_task(
		func(number: int) -> void:
			plots.around(tiles[number])
			index.ground_level(tiles[number]),
		tiles.size(), 4
	)
	WorkerThreadPool.wait_for_group_task_completion(task)
