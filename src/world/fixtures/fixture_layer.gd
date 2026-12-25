class_name FixtureLayer
extends TileLayer
## Freistehende Gegenstände: Papierkörbe, Wegkreuze, Spielgeräte, Gräber und Ähnliches.

var _world: WorldData
var _index: WorldIndex
var _materials: WorldMaterials


func _init(
	world: WorldData, index: WorldIndex, materials: WorldMaterials, p_radius: float
) -> void:
	_world = world
	_index = index
	_materials = materials
	radius = p_radius
	priority_factor = 1.15


func build(tile: Vector2i) -> Variant:
	var numbers: PackedInt32Array = _index.fixtures.get(tile, PackedInt32Array())
	if numbers.is_empty():
		return null
	var area: Rect2 = WorldStreamer.tile_rect(tile)
	var origin: Vector3 = Vector3(area.position.x, 0.0, area.position.y)
	var batches: PartBatches = PartBatches.new()
	for number: int in numbers:
		var pose: Transform3D = _pose(number)
		pose.origin -= origin
		var kind: Fixture.Kind = _world.fixture_kinds[number] as Fixture.Kind
		batches.place(FixtureKit.part(kind, hash(number)), pose, Color.WHITE)
	return PartSorter.collect(_materials.fixture_kit().atlas, batches.buffers)


func instantiate(data: Variant) -> Node3D:
	var node: Node3D = Node3D.new()
	PartSorter.add_nodes(node, data as Array[PartSorter.Batch])
	return node


func _pose(number: int) -> Transform3D:
	var entry: Vector3 = _world.fixtures[number]
	var place: Vector2 = Vector2(entry.x, entry.y)
	return Fixture.pose(Vector3(place.x, _index.standing_height(place), place.y), entry.z)


## Hindernisse einer Kachel, relativ zu ihrer Ecke.
func add_obstacles(target: SurfaceBuilder, tile: Vector2i) -> void:
	var area: Rect2 = WorldStreamer.tile_rect(tile)
	var origin: Vector3 = Vector3(area.position.x, 0.0, area.position.y)
	for number: int in _index.fixtures.get(tile, PackedInt32Array()) as PackedInt32Array:
		var kind: Fixture.Kind = _world.fixture_kinds[number] as Fixture.Kind
		if not Fixture.OBSTACLES.has(kind):
			continue
		var half: Vector3 = Fixture.OBSTACLES[kind]
		var pose: Transform3D = _pose(number)
		target.add_box(
			pose.origin + Vector3.UP * half.y - origin, pose.basis * Basis.from_scale(half)
		)
