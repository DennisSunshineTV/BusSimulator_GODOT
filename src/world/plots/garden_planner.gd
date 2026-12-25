class_name GardenPlanner
extends RefCounted
## Bepflanzt Vorgarten und Garten und stellt auf, was dort steht.

var _site: PlotSite


func _init(site: PlotSite) -> void:
	_site = site


func add_front() -> void:
	var house: Rect2 = _site.house
	var choice: float = _site.between(0.0, 1.0)
	if choice < 0.4:
		_plant_house_bed()
	elif choice < 0.55:
		_lay_gravel_garden()
	var edge: float = _site.front_edge(house.get_center().x)
	var depth: float = house.position.y - edge
	var width: float = _site.area.size.x
	if depth > 4.2 and _site.chance(0.4):
		var tree: Vector2 = Vector2(
			_site.area.position.x + _site.between(0.15, 0.85) * width, edge + depth * _site.between(0.35, 0.6)
		)
		var species: TreeSpecies.Id = TreeSpecies.Id.FRUIT if _site.chance(0.6) else TreeSpecies.Id.BIRCH
		var size: float = _site.between(0.6, 0.85) if species == TreeSpecies.Id.FRUIT else _site.between(0.4, 0.55)
		_site.try_plant(species, _site.plot.to_world(tree), size)
	for _shrub: int in _site.random.randi_range(1, 2 + int(width / 5.0)):
		var place: Vector2 = Vector2(
			_site.area.position.x + _site.between(0.05, 0.95) * width, edge + depth * _site.between(0.2, 0.9)
		)
		_site.try_plant(_shrub_species(), _site.plot.to_world(place), _site.between(0.4, 0.7))
	if _site.chance(0.12):
		var lantern: Vector2 = _site.plot.to_world(Vector2(house.position.x + 0.8, edge + depth * 0.5))
		if _site.is_free(lantern, 0.4):
			_site.add_item(Plot.Thing.LANTERN, lantern, _site.plot.inward, 0.3)


func _shrub_species() -> TreeSpecies.Id:
	var choice: float = _site.between(0.0, 1.0)
	if choice < 0.5:
		return TreeSpecies.Id.FLOWERING
	return TreeSpecies.Id.BUSH if choice < 0.82 else TreeSpecies.Id.THUJA


## Beet entlang der Hausfront, an der Tür unterbrochen.
func _plant_house_bed() -> void:
	const DEPTH: float = 1.0
	var house: Rect2 = _site.house
	var front: float = house.position.y
	var door: float = NAN
	for opening: PlotSite.Opening in _site.openings_of(_site.house_model, BuildingModel.Opening.DOOR):
		if opening.out.y < -0.7:
			door = opening.center.x
	var spans: Array[Vector2] = [Vector2(house.position.x + 0.2, house.end.x - 0.2)]
	if not is_nan(door):
		spans = [Vector2(house.position.x + 0.2, door - 1.1), Vector2(door + 1.1, house.end.x - 0.2)]
	for span: Vector2 in spans:
		if span.y - span.x < 1.2:
			continue
		var middle: Vector2 = _site.plot.to_world(Vector2((span.x + span.y) * 0.5, front - DEPTH * 0.6))
		if not _site.is_free(middle, 0.4):
			continue
		if _site.add_rect(
			Vector2(span.x, front - DEPTH), Vector2(span.y, front - 0.1), Plot.Paving.BED
		) == null:
			continue
		var x: float = span.x + 0.45
		while x < span.y - 0.3:
			var place: Vector2 = _site.plot.to_world(Vector2(x, front - DEPTH * _site.between(0.45, 0.65)))
			_site.add_plant(_shrub_species(), place, _site.between(0.28, 0.5))
			x += _site.between(0.7, 1.2)


## Pflegeleichter Vorgarten aus Splitt mit einzelnen Gehölzen.
func _lay_gravel_garden() -> void:
	const SETBACK: float = 0.7
	var house: Rect2 = _site.house
	var back: float = house.position.y - 0.15
	var cuts: PackedFloat32Array = [house.position.x, house.end.x]
	for patch: Plot.Patch in _site.plot.patches:
		for corner: Vector2 in patch.corners:
			var x: float = _site.plot.to_local(corner).x
			if x > house.position.x and x < house.end.x:
				cuts.append(x)
	cuts.sort()
	for index: int in cuts.size() - 1:
		var left: float = cuts[index] + 0.15
		var right: float = cuts[index + 1] - 0.15
		# Die Straße verläuft oft schräg zum Haus.
		var near_left: float = _site.front_edge(left) + SETBACK
		var near_right: float = _site.front_edge(right) + SETBACK
		var near: float = maxf(near_left, near_right)
		if right - left < 1.1 or back - near < 0.8:
			continue
		if _site.is_paved(Vector2((left + right) * 0.5, (near + back) * 0.5)):
			continue
		if _site.add_patch(
			[
				Vector2(left, near_left), Vector2(right, near_right), Vector2(right, back),
				Vector2(left, back)
			],
			Plot.Paving.GRAVEL, false
		) == null:
			continue
		for _number: int in _site.random.randi_range(1, 3):
			var at: Vector2 = Vector2(
				lerpf(left, right, _site.between(0.2, 0.8)), lerpf(near, back, _site.between(0.2, 0.8))
			)
			var species: TreeSpecies.Id = TreeSpecies.Id.THUJA if _site.chance(0.5) else TreeSpecies.Id.BUSH
			_site.add_plant(species, _site.plot.to_world(at), _site.between(0.3, 0.45))


func add_back() -> void:
	var from: float = _site.house.end.y + 1.0
	var depth: float = _site.area.end.y - from
	if depth < 3.0:
		return
	var size: float = depth * _site.area.size.x
	_furnish_garden(from, depth)
	for _tree: int in clampi(int(size / 90.0 * _site.between(0.5, 1.6)), 0, 7):
		var place: Vector2 = _garden_spot(from, depth)
		var choice: float = _site.between(0.0, 1.0)
		if choice < 0.7:
			_site.try_plant(TreeSpecies.Id.FRUIT, place, _site.between(0.65, 1.05))
		elif choice < 0.82:
			_site.try_plant(TreeSpecies.Id.BIRCH, place, _site.between(0.5, 0.8))
		elif choice < 0.92:
			_site.try_plant(TreeSpecies.Id.LINDEN, place, _site.between(0.45, 0.65))
		else:
			_site.try_plant(TreeSpecies.Id.SPRUCE, place, _site.between(0.35, 0.6))
	for _shrub: int in clampi(int(size / 32.0), 1, 14):
		_site.try_plant(_shrub_species(), _garden_spot(from, depth), _site.between(0.55, 0.95))


func _garden_spot(from: float, depth: float) -> Vector2:
	return _site.plot.to_world(Vector2(
		_site.area.position.x + _site.between(0.05, 0.95) * _site.area.size.x,
		from + _site.between(0.08, 0.95) * depth
	))


func _furnish_garden(from: float, depth: float) -> void:
	# Art, Wahrscheinlichkeit, Platzbedarf.
	const CHOICES: Array[Array] = [
		[Plot.Thing.TRAMPOLINE, 0.12, 1.9], [Plot.Thing.SWING, 0.14, 1.8],
		[Plot.Thing.WASHING_LINE, 0.2, 1.5], [Plot.Thing.WOOD_STACK, 0.18, 1.3],
		[Plot.Thing.GREENHOUSE, 0.1, 2.0], [Plot.Thing.SANDBOX, 0.08, 1.1],
	]
	for choice: Array in CHOICES:
		var share: float = choice[1]
		var radius: float = choice[2]
		if not _site.chance(share):
			continue
		for _attempt: int in 4:
			var place: Vector2 = _garden_spot(from, depth)
			if _site.is_free(place, radius):
				_site.add_item(
					choice[0] as Plot.Thing, place,
					_site.plot.along if _site.chance(0.5) else _site.plot.inward, radius
				)
				break
	if depth > 8.0 and _site.chance(0.3):
		_dig_vegetable_beds(from, depth)


func _dig_vegetable_beds(from: float, depth: float) -> void:
	const BED: Vector2 = Vector2(1.2, 3.6)
	var corner: Vector2 = Vector2(
		_site.area.position.x + _site.between(0.15, 0.6) * _site.area.size.x,
		from + depth * _site.between(0.4, 0.6)
	)
	for bed: int in 3:
		var start: Vector2 = corner + Vector2(bed * (BED.x + 0.5), 0.0)
		var center: Vector2 = _site.plot.to_world(start + BED * 0.5)
		if _site.is_free(center, 1.7) and _site.add_rect(start, start + BED, Plot.Paving.BED) != null:
			for row: int in 5:
				_site.add_plant(
					TreeSpecies.Id.BUSH, _site.plot.to_world(start + Vector2(BED.x * 0.5, 0.45 + row * 0.68)),
					_site.between(0.13, 0.22)
				)
