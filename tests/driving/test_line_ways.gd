extends TestCase
## Auf den Wegen aller Linien ist Platz für einen Bus: keine Bäume, Schilder, Mauern oder Böschungen.
##
## Ein Quader von der Größe eines Normalbusses gleitet über jeden Linienweg durch die echte Kollision.
## Das findet Hindernisse in Minuten, für die sonst alle Linien in beiden Richtungen zu fahren wären.

## Der Testlauf teilt nicht die Datei, sondern die Linien auf.
const SPLITS_ITSELF: bool = true
const _WHEELBASE: float = 5.9
const _FRONT_OVERHANG: float = 2.8
## Etwas breiter als ein Bus, weil er seine Linie nicht auf den Zentimeter trifft.
const _BOX: Vector2 = Vector2(2.65, 11.8)
const _HEIGHT: float = 3.17
## So hoch über der Fahrbahn beginnt der Quader; darunter liegen Bordsteine und Kuppen.
const _CLEARANCE: float = 0.62
const _ROOF_CLEARANCE: float = 1.6
const _STEP: float = 0.75
const _BESIDE: float = 12.0
const _MASK: int = CollisionLayer.GROUND | CollisionLayer.STRUCTURE

## Eingehängte Kacheln. Alle zusammen wären mehr Körper, als die Physik zulässt.
var _shown: Dictionary[Vector2i, CollisionTile] = {}


func test_nothing_blocks_a_line() -> void:
	var fixture: WorldFixture = await WorldFixture.shared(get_tree())
	var lines: Array[String] = []
	for route: LineRoute in LineNetwork.shared().routes:
		if route.line not in lines:
			lines.append(route.line)
	lines.assign(own_share(lines))
	var routes: Array[LineRoute] = LineNetwork.shared().routes.filter(
		func(route: LineRoute) -> bool: return route.line in lines
	)
	var tiles: Array[Vector2i] = _tiles_along(routes)
	var pieces: Dictionary[Vector2i, Array] = await _build_collision(fixture, tiles)
	var body: PhysicsShapeQueryParameters3D = _create_query(_CLEARANCE, _MASK)
	# Brücken gehören zur Fahrbahn. Weiter unten käme der starre Quader ihr an Kuppen zu nahe.
	var top: PhysicsShapeQueryParameters3D = _create_query(_ROOF_CLEARANCE, CollisionLayer.ROAD)
	for route: LineRoute in routes:
		await _show_collision(pieces, _tiles_along([route]))
		_drive_along(route, [body, top], fixture.index)
	check(tiles.size() > lines.size() * 20, "%d Kacheln geprüft" % tiles.size())


static func _create_query(clearance: float, mask: int) -> PhysicsShapeQueryParameters3D:
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(_BOX.x, _HEIGHT - clearance, _BOX.y)
	query.shape = box
	query.collision_mask = mask
	return query


func _tiles_along(routes: Array[LineRoute]) -> Array[Vector2i]:
	var tiles: Dictionary[Vector2i, bool] = {}
	for route: LineRoute in routes:
		for place: Vector3 in route.path:
			for side: Vector2 in [
				Vector2(_BESIDE, _BESIDE), Vector2(-_BESIDE, _BESIDE), Vector2(_BESIDE, -_BESIDE),
				Vector2(-_BESIDE, -_BESIDE)
			] as Array[Vector2]:
				tiles[WorldStreamer.tile_of(Vector2(place.x, place.z) + side)] = true
	return tiles.keys()


func _build_collision(
	fixture: WorldFixture, tiles: Array[Vector2i]
) -> Dictionary[Vector2i, Array]:
	const THREADS: int = 6
	var layer: CollisionLayer = CollisionLayer.new(
		fixture.world, fixture.index, fixture.plots, fixture.materials, 100.0
	)
	var data: Array = []
	data.resize(tiles.size())
	var task: int = WorkerThreadPool.add_group_task(
		func(number: int) -> void: data[number] = layer.build(tiles[number]), tiles.size(), THREADS
	)
	while not WorkerThreadPool.is_group_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_group_task_completion(task)
	var pieces: Dictionary[Vector2i, Array] = {}
	for number: int in tiles.size():
		pieces[tiles[number]] = (data[number] as Array[CollisionLayer.Piece]).filter(
			func(piece: CollisionLayer.Piece) -> bool:
				return piece.layer & (_MASK | CollisionLayer.ROAD) != 0
		)
	return pieces


## Hängt genau diese Kacheln ein.
func _show_collision(pieces: Dictionary[Vector2i, Array], tiles: Array[Vector2i]) -> void:
	for place: Vector2i in _shown.keys():
		if place not in tiles:
			_shown[place].free()
			_shown.erase(place)
	for place: Vector2i in tiles:
		if _shown.has(place):
			continue
		var tile: CollisionTile = CollisionTile.new()
		tile.pending.assign(pieces[place])
		tile.flush()
		var corner: Vector2 = WorldStreamer.tile_rect(place).position
		tile.position = Vector3(corner.x, 0.0, corner.y)
		add_child(tile)
		_shown[place] = tile
	await get_tree().physics_frame
	await get_tree().physics_frame


## Punkt auf der Linie, in Höhe der Fahrbahn: Auf Kreuzungen kennt die Linie sie nur ungefähr.
static func _on_road(route: LineRoute, distance: float, index: WorldIndex) -> Vector3:
	const APART: float = 1.0
	var place: Vector3 = route.point_at(distance)
	var flat: Vector2 = Vector2(place.x, place.z)
	var height: float = index.ground_level(WorldStreamer.tile_of(flat)).road_height_at(flat)
	# Unter Brücken ist die oberste Fahrbahn nicht die eigene.
	return Vector3(place.x, height, place.z) if absf(height - place.y) < APART else place


## Die Vorderachse folgt der Linie, die Hinterachse läuft nach.
func _drive_along(
	route: LineRoute, queries: Array[PhysicsShapeQueryParameters3D], index: WorldIndex
) -> void:
	var space: PhysicsDirectSpaceState3D = get_viewport().world_3d.direct_space_state
	var rear: Vector3 = _on_road(route, 0.0, index)
	var distance: float = _WHEELBASE
	while distance < route.length():
		var front: Vector3 = _on_road(route, distance, index)
		var ahead: Vector3 = (front - rear).normalized()
		rear = front - ahead * _WHEELBASE
		var right: Vector3 = ahead.cross(Vector3.UP).normalized()
		var up: Vector3 = right.cross(ahead)
		var hits: Array[Vector3] = []
		for query: PhysicsShapeQueryParameters3D in queries:
			var height: float = _HEIGHT - (query.shape as BoxShape3D).size.y * 0.5
			query.transform = Transform3D(
				Basis(right, up, -ahead), front + ahead * (_FRONT_OVERHANG - _BOX.y * 0.5) + up * height
			)
			hits.append_array(space.collide_shape(query, 1))
		if not hits.is_empty():
			check(false, "%s nach %s: Hindernis nach %.0f m bei %s" % [
				route.line, route.destination, distance, hits[1]
			])
			distance += _BOX.y
		distance += _STEP
