extends TestCase
## Aufstellen des Busses in der Fahrspur, auch wo Straßen übereinander liegen.

var _index: WorldIndex


func _setup() -> void:
	_index = (await WorldFixture.shared(get_tree())).index


static func _stations() -> PackedFloat32Array:
	return [2.8, 8.7]


## Stützpunkte auf einer Straße [param along] Meter nach deren Anfang, in Richtung der Strecke.
func _anchors_on(geometry: RoadGeometry, along: float) -> PackedVector3Array:
	var ahead: Vector3 = geometry.sample(along + 0.5, 0.0) - geometry.sample(along - 0.5, 0.0)
	return BusPlacement.anchors_at(
		_index, _stations(), geometry.sample(along, 0.5), Vector2(ahead.x, ahead.z).normalized()
	)


func test_bus_stands_in_its_lane() -> void:
	await _setup()
	var checked: int = 0
	for number: int in range(0, _index.geometries.size(), 23):
		var geometry: RoadGeometry = _index.geometries[number]
		if not geometry.segment.is_drivable() or geometry.length() < 40.0:
			continue
		var along: float = geometry.length() * 0.5
		var anchors: PackedVector3Array = _anchors_on(geometry, along)
		check_equal(anchors.size(), 2, "Vorder- und Hinterachse")
		var lane: Vector3 = geometry.sample(along, maxf(0.0, geometry.half_at(along) - 1.62))
		check(anchors[0].distance_to(lane) < 0.3, "Vorderachse in der Spur bei %s" % lane)
		var behind: Vector3 = geometry.sample(along - 5.9, 0.0)
		var gap: Vector2 = Vector2(anchors[1].x - behind.x, anchors[1].z - behind.z)
		check(gap.length() < geometry.half_at(along - 5.9) + 0.3, "Hinterachse auf der Straße bei %s" % behind)
		checked += 1
	check(checked > 40, "%d Straßen geprüft" % checked)


## Unter einer Brücke steht der Bus auf der unteren Straße, auf ihr auf der Brücke.
func test_bus_stays_on_its_level_at_bridges() -> void:
	const LEAST_GAP: float = 3.5
	await _setup()
	var places: int = 0
	for geometry: RoadGeometry in _index.geometries:
		if not geometry.segment.is_drivable():
			continue
		var along: float = 12.0
		while along < geometry.length() - 12.0:
			var road: Vector3 = geometry.sample(along, 0.5)
			along += 4.0
			var other: RoadSpot = null
			for level: float in [road.y - 6.5, road.y + 6.5] as Array[float]:
				if other == null:
					other = _index.lane_at(Vector3(road.x, level, road.z), geometry, 6.5 - LEAST_GAP)
			if other == null:
				continue
			for anchor: Vector3 in _anchors_on(geometry, along - 4.0):
				check(
					absf(anchor.y - road.y) < 1.5,
					"Bei %s auf der eigenen Straße (%.1f m daneben)" % [road, anchor.y - road.y]
				)
			places += 1
	check(places > 40, "%d Stellen über und unter Brücken" % places)
