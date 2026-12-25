extends TestCase
## Prüft das Gelände abseits der Straßen: Felshänge und ausgleichende Ebenen.

static var _world: WorldData = load(WorldData.PATH)


func test_plane_balances_the_corners() -> void:
	var outline: PackedVector3Array = [
		Vector3(0, 1.1, 0), Vector3(10, 1.9, 0), Vector3(10, 4.1, 20), Vector3(0, 2.9, 20)
	]
	for corners: PackedVector3Array in [outline, _reversed(outline)] as Array[PackedVector3Array]:
		var plane: Plane = Polygons.plane_of(corners)
		check(plane.normal.y > 0.9, "Oberseite zeigt nach oben: %s" % plane.normal)
		for corner: Vector3 in corners:
			check(absf(plane.distance_to(corner)) < 0.15, "Ecke %s liegt nah an der Ebene" % corner)


static func _reversed(points: PackedVector3Array) -> PackedVector3Array:
	var result: PackedVector3Array = points.duplicate()
	result.reverse()
	return result


## An Felshängen wurzelt kein Baum, höchstens Gebüsch.
func test_no_trees_on_cliffs() -> void:
	const STEEP: float = 1.4
	const FAR_DOWN: Vector2 = Vector2(-3336.0, -2040.0)
	var index: WorldIndex = WorldIndex.create(_world)
	var placer: TreePlacer = TreePlacer.new(_world, index, index.plots)
	var tile: Vector2i = WorldStreamer.tile_of(FAR_DOWN)
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	var batches: Dictionary[Vector3i, TreePlacer.Batch] = placer.place(tile, 1)
	var count: int = 0
	var bushes: PackedInt32Array = []
	for variant: int in TreeSpecies.VARIANTS:
		bushes.append(TreeSpecies.kind_of(TreeSpecies.Id.BUSH, variant))
	for key: Vector3i in batches:
		var buffer: PackedFloat32Array = batches[key].buffer
		for plant: int in batches[key].count():
			var at: int = plant * TreePlacer.Batch.STRIDE
			var place: Vector2 = corner + Vector2(buffer[at + 3], buffer[at + 11])
			count += 1
			if not bushes.has(key.z):
				check(_slope_at(place) < STEEP, "Baum am Felshang bei %s" % place)
	check(count > 100, "%d Pflanzen geprüft" % count)


func _slope_at(place: Vector2) -> float:
	var step: float = _world.grid_step
	return Vector2(
		_world.height_at(place + Vector2(step, 0.0)) - _world.height_at(place - Vector2(step, 0.0)),
		_world.height_at(place + Vector2(0.0, step)) - _world.height_at(place - Vector2(0.0, step))
	).length() / (step * 2.0)
