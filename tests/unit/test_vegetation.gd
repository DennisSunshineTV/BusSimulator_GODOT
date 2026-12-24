extends TestCase
## Prüft Wuchs und Detailstufen der Bäume, Bodenpflanzen und das feine Bodenraster.

const _TILES: Array[Vector2i] = [Vector2i(-10, 1), Vector2i(9, -3), Vector2i(1, -1)]

static var _world: WorldData
static var _index: WorldIndex
static var _plots: PlotIndex


func _load_world() -> void:
	if _world == null:
		_world = load(WorldData.PATH)
		_index = WorldIndex.create(_world)
		_plots = PlotIndex.new(_world, _index)


func _build(kind: int, detail: TreeMeshBuilder.Detail) -> TreeMeshBuilder:
	var species: TreeSpecies = TreeSpecies.of(TreeSpecies.species_of(kind))
	return TreeMeshBuilder.create(
		species, TreeSkeleton.grow(species, kind % TreeSpecies.VARIANTS), detail
	)


static func _size_of(builder: TreeMeshBuilder) -> AABB:
	var vertices: PackedVector3Array = builder.wood.vertices + builder.leaves.vertices
	var box: AABB = AABB(vertices[0], Vector3.ZERO)
	for vertex: Vector3 in vertices:
		box = box.expand(vertex)
	return box


static func _triangles(builder: TreeMeshBuilder) -> int:
	return floori((builder.wood.indices.size() + builder.leaves.indices.size()) / 3.0)


func test_detail_levels_share_the_same_shape() -> void:
	for kind: int in TreeSpecies.kind_count():
		var full: TreeMeshBuilder = _build(kind, TreeMeshBuilder.Detail.FULL)
		var reduced: TreeMeshBuilder = _build(kind, TreeMeshBuilder.Detail.REDUCED)
		var label: String = TreeSpecies.Id.find_key(TreeSpecies.species_of(kind))
		check(_triangles(full) < 8500, "%s fein: %d Dreiecke" % [label, _triangles(full)])
		check(
			_triangles(reduced) < _triangles(full) * 0.2,
			"%s vereinfacht: %d Dreiecke" % [label, _triangles(reduced)]
		)
		var large: AABB = _size_of(full)
		var small: AABB = _size_of(reduced)
		# Bei Sträuchern ist eine Karte fast so groß wie die ganze Pflanze.
		var is_shrub: bool = large.size.y < 4.0
		check_near(small.size.y, large.size.y, large.size.y * (0.35 if is_shrub else 0.12), "Höhe %s" % label)
		check_near(small.size.x, large.size.x, large.size.x * 0.3, "Breite %s" % label)
		check(large.position.y > -1.5, "%s steht auf dem Boden" % label)


func test_growth_is_deterministic() -> void:
	var first: TreeMeshBuilder = _build(0, TreeMeshBuilder.Detail.FULL)
	var second: TreeMeshBuilder = _build(0, TreeMeshBuilder.Detail.FULL)
	check(first.leaves.vertices == second.leaves.vertices, "Gleicher Baum")


func test_plant_parts_stay_inside_their_image() -> void:
	for id: StringName in SurfaceRecipes.HERBS:
		var kind: HerbPlan.Kind = SurfaceRecipes.HERBS.find(id) as HerbPlan.Kind
		var plan: HerbPlan = HerbPlan.create(kind)
		var parts: PackedFloat32Array = plan.grow(3)
		check(parts.size() > 20 * PartPlan.FLOATS_PER_PART, "%s hat genug Teile" % id)
		check(parts == HerbPlan.create(kind).grow(3), "%s wächst immer gleich" % id)
		var frame: Rect2 = Rect2(Vector2.ZERO, Vector2(plan.size, plan.size))
		for at: int in range(0, parts.size(), PartPlan.FLOATS_PER_PART):
			var tip: Vector2 = Vector2(parts[at + 2], parts[at + 3])
			check(frame.has_point(tip), "%s: Teil bei %s ragt hinaus" % [id, tip])


## Die Ladeentfernungen richten sich nach festen Höchstwerten.
func test_profiles_stay_within_loaded_ranges() -> void:
	for level: int in Graphics.Quality.size():
		var profile: GraphicsProfile = Graphics.profile_for(level as Graphics.Quality)
		check(
			profile.tree_detail <= VegetationLibrary.MAX_DETAIL,
			"Baumdetail %s" % profile.display_name
		)
		check(
			profile.grass_distance <= GroundDetailLayer.new(null, null, null).radius,
			"Grasweite %s" % profile.display_name
		)


func test_neighbouring_tiles_use_different_slots() -> void:
	for origin: Vector2i in [Vector2i(-11, -7), Vector2i(-2, -2), Vector2i(5, 3)] as Array[Vector2i]:
		var used: Dictionary[int, bool] = {}
		for x: int in 3:
			for y: int in 3:
				used[GroundDetailLayer.slot_of(origin + Vector2i(x, y))] = true
		check_equal(used.size(), 9, "Ebenen rund um %s" % origin)


func test_ground_detail_covers_roads_and_buildings() -> void:
	_load_world()
	for tile: Vector2i in _TILES:
		var detail: GroundDetail = GroundDetail.create(_world, _index, _plots, tile)
		var area: Rect2 = WorldStreamer.tile_rect(tile).grow(-1.0)
		var missed: PackedVector2Array = []
		var checked: int = 0
		for part: Vector3i in WorldIndex.items(_index.roads, tile):
			var geometry: RoadGeometry = _index.geometries[part.x]
			# Die äußersten Punkte liegen genau auf der Kante.
			for index: int in range(maxi(part.y, 1), mini(part.z + 1, geometry.points.size() - 1)):
				var place: Vector2 = Vector2(geometry.points[index].x, geometry.points[index].z)
				if area.has_point(place):
					checked += 1
					if detail.cover_at(place) != GroundDetail.Cover.PAVED:
						missed.append(place)
		for building: BuildingData in WorldIndex.items(_index.buildings, tile):
			var corners: PackedInt32Array = Geometry2D.triangulate_polygon(building.footprint)
			if corners.size() < 3:
				continue
			var middle: Vector2 = Vector2.ZERO
			for corner: int in 3:
				middle += building.footprint[corners[corner]] / 3.0
			if area.has_point(middle):
				checked += 1
				if detail.cover_at(middle) != GroundDetail.Cover.PAVED:
					missed.append(middle)
		check(checked > 20, "Genug Stellen in %s: %d" % [tile, checked])
		check(missed.is_empty(), "Unbefestigt in %s: %s" % [tile, missed])


## Neben der Fahrbahn stehen Pflanzen auf dem Bankett, nicht darunter. Höher liegen sie nur, wo
## sich die Bankette zweier Straßen überlagern.
func test_ground_detail_lifts_plants_onto_verges() -> void:
	_load_world()
	var checked: int = 0
	var lowest: float = 0.0
	var off: int = 0
	for tile: Vector2i in _TILES:
		var detail: GroundDetail = GroundDetail.create(_world, _index, _plots, tile)
		var area: Rect2 = WorldStreamer.tile_rect(tile).grow(-4.0)
		for part: Vector3i in WorldIndex.items(_index.roads, tile):
			var geometry: RoadGeometry = _index.geometries[part.x]
			var segment: RoadSegment = geometry.segment
			if segment.bridge or segment.sidewalk_right > 0.0 or not segment.is_drivable():
				continue
			for index: int in range(part.y + 1, part.z):
				var edge: Vector3 = geometry.points[index] + geometry.sides[index] * (
					segment.width * 0.5 + 0.7
				)
				var place: Vector2 = Vector2(edge.x, edge.z)
				if not area.has_point(place) or detail.cover_at(place) != GroundDetail.Cover.VERGE:
					continue
				var ground: float = _world.surface_height_at(place)
				var wanted: float = maxf(edge.y - 0.066, ground)
				var error: float = ground + detail.lift_at(place) - wanted
				checked += 1
				lowest = minf(lowest, error)
				off += 1 if absf(error) > 0.1 else 0
	check(checked > 60, "Genug Bankette geprüft: %d" % checked)
	check(lowest > -0.15, "Tiefste Pflanze %.2f m unter dem Bankett" % -lowest)
	check(off < checked * 0.1, "%d von %d Stellen weichen ab" % [off, checked])
