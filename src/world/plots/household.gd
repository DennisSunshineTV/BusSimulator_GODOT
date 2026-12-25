class_name Household
extends RefCounted
## Haus mit seinen Nebengebäuden und der Lage zur Straße.

const _STREET_REACH: float = 42.0

var house: BuildingData
var buildings: Array[BuildingData] = []
var bounds: Rect2
## Stelle am Gehwegrand; ungültig, wenn keine Straße nah genug ist.
var origin: Vector2
var inward: Vector2
var has_street: bool = false


static func create(p_house: BuildingData, index: WorldIndex) -> Household:
	var household: Household = Household.new()
	household.house = p_house
	household.add(p_house)
	var spot: RoadSpot = index.street_spot(p_house.bounds.get_center(), _STREET_REACH)
	if spot == null:
		return household
	household.has_street = true
	household.origin = spot.walk_edge()
	var toward: Vector3 = spot.at(0.0, 1.0) - spot.at(0.0, 0.0)
	household.inward = Vector2(toward.x, toward.z).normalized() * signf(spot.offset)
	return household


func add(building: BuildingData) -> void:
	buildings.append(building)
	bounds = building.bounds if buildings.size() == 1 else bounds.merge(building.bounds)
