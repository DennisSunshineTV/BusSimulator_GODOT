class_name HouseShifter
extends RefCounted
## Rückt Häuser ein Stück zurück, deren Ecken den Bussen in engen Gassen im Weg stehen. In der Karte
## sind Straßen nur Linien; ihre Breite ist geschätzt, und in alten Ortskernen ragen Grundrisse
## dadurch in die Fahrbahn.

## Weiter rückt kein Haus.
const _FARTHEST: float = 1.2
## Mehr aneinandergebaute Häuser rücken nicht gemeinsam.
const _MOST_ATTACHED: int = 5
const _TOUCHING: float = 0.15

var _clearer: SweepClearer
var _index: WorldIndex


func _init(clearer: SweepClearer, index: WorldIndex) -> void:
	_clearer = clearer
	_index = index


## Liefert die Zahl der verrückten Häuser.
func shift(buildings: Array[BuildingData]) -> int:
	var moved: int = 0
	for building: BuildingData in buildings:
		if building.kind == WorldTypes.BuildingKind.CANOPY:
			continue
		var push: Vector2 = _push_on(building)
		if push == Vector2.ZERO:
			continue
		var group: Array[BuildingData] = _attached_to(building)
		if group.size() <= _MOST_ATTACHED and _has_room(group, push):
			for house: BuildingData in group:
				house.footprint = _moved(house.footprint, push)
				house.update_bounds()
			moved += group.size()
	return moved


## Weitester Schritt, den ein vorbeifahrender Bus an einer Stelle der Außenwand verlangt.
func _push_on(building: BuildingData) -> Vector2:
	const SPACING: float = 0.5
	const REACH: float = 0.1
	var result: Vector2 = Vector2.ZERO
	if not _clearer.has_buses_near(building.bounds):
		return result
	for corner: int in building.footprint.size():
		var from: Vector2 = building.footprint[corner - 1]
		var to: Vector2 = building.footprint[corner]
		var pieces: int = maxi(ceili(from.distance_to(to) / SPACING), 1)
		for piece: int in pieces:
			var push: Vector2 = _clearer.push_at(from.lerp(to, float(piece) / pieces), REACH)
			if push.length_squared() > result.length_squared():
				result = push
	return result.limit_length(_FARTHEST)


## Das Haus mit allen, die unmittelbar oder über ein anderes daran angebaut sind.
func _attached_to(building: BuildingData) -> Array[BuildingData]:
	var group: Array[BuildingData] = [building]
	var next: int = 0
	while next < group.size() and group.size() <= _MOST_ATTACHED:
		var house: BuildingData = group[next]
		next += 1
		for other: BuildingData in _index.buildings_in(house.bounds.grow(_TOUCHING)):
			if other not in group and _touch(house.footprint, other.footprint):
				group.append(other)
	return group


static func _touch(one: PackedVector2Array, other: PackedVector2Array) -> bool:
	for grown: PackedVector2Array in Geometry2D.offset_polygon(one, _TOUCHING):
		if not Geometry2D.intersect_polygons(grown, other).is_empty():
			return true
	return false


## Ob am neuen Platz kein anderes Haus steht.
func _has_room(group: Array[BuildingData], push: Vector2) -> bool:
	for house: BuildingData in group:
		var target: PackedVector2Array = _moved(house.footprint, push)
		for other: BuildingData in _index.buildings_in(house.bounds.grow(_FARTHEST)):
			if other not in group and not Geometry2D.intersect_polygons(target, other.footprint).is_empty():
				return false
	return true


static func _moved(outline: PackedVector2Array, push: Vector2) -> PackedVector2Array:
	var result: PackedVector2Array = []
	for point: Vector2 in outline:
		result.append(point + push)
	return result
