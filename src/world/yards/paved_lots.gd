class_name PavedLots
extends RefCounted
## Fasst Hofflächen und die Fahrgassen zwischen ihnen zu Plätzen zusammen. Ein Platz wurde in
## einem Zug asphaltiert; seine Teile haben deshalb dasselbe Alter und dieselbe Zufallsbasis.

## So weit jenseits einer Kante wird nach dem Nachbarn gesucht.
const _PROBE: float = 0.3

var _index: WorldIndex
var _yards: Array[YardData]
var _numbers: Dictionary[YardData, int] = {}
## Vorgänger je Teil: erst die Höfe, dahinter die Straßen.
var _parents: PackedInt32Array = []


## Setzt [member YardData.character] aller Höfe und passt die Fahrgassen daran an.
static func unite(index: WorldIndex, yards: Array[YardData]) -> void:
	var lots: PavedLots = PavedLots.new()
	lots._index = index
	lots._yards = yards
	for number: int in yards.size() + index.geometries.size():
		lots._parents.append(number)
	for number: int in yards.size():
		lots._numbers[yards[number]] = number
	for number: int in yards.size():
		lots._join_neighbours(number)
	for number: int in index.geometries.size():
		if index.geometries[number].segment.road_class == WorldTypes.RoadClass.SERVICE:
			lots._join_aisle(number)
	lots._assign()


## Teilflächen desselben Platzes stoßen an Nähten aneinander.
func _join_neighbours(number: int) -> void:
	var yard: YardData = _yards[number]
	for edge: int in yard.edges.size():
		if yard.edges[edge] == YardData.Edge.SEAM:
			var middle: Vector2 = (yard.outline[edge] + yard.outline[(edge + 1) % yard.outline.size()]) * 0.5
			_join_yard_at(number, middle + yard.outward(edge) * _PROBE)


func _join_aisle(number: int) -> void:
	const SAMPLES: PackedFloat32Array = [0.25, 0.5, 0.75]
	var geometry: RoadGeometry = _index.geometries[number]
	for share: float in SAMPLES:
		var at: float = geometry.length() * share
		var reach: float = geometry.half_at(at) + _PROBE
		for side: float in [-reach, reach] as Array[float]:
			var place: Vector3 = geometry.sample(at, side)
			_join_yard_at(_yards.size() + number, Vector2(place.x, place.z))


func _join_yard_at(part: int, place: Vector2) -> void:
	var other: YardData = _index.yard_at(place)
	if other == null:
		return
	# Der Hof mit der kleineren Nummer gibt den Ton an.
	var a: int = _root(part)
	var b: int = _root(_numbers[other])
	_parents[maxi(a, b)] = mini(a, b)


func _root(part: int) -> int:
	while _parents[part] != part:
		_parents[part] = _parents[_parents[part]]
		part = _parents[part]
	return part


func _assign() -> void:
	for number: int in _yards.size():
		var root: int = _root(number)
		if root == number:
			_yards[number].character = StreetCharacter.of_lot(_yards[number].outline[0])
		else:
			_yards[number].character = _yards[root].character
	for number: int in _index.geometries.size():
		var root: int = _root(_yards.size() + number)
		if root < _yards.size():
			_index.geometries[number].character = _yards[root].character
