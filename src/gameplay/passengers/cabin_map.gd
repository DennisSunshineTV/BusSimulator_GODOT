class_name CabinMap
extends RefCounted
## Plätze und Wege der Fahrgäste in einem Bus.
##
## Punkte im Bus: x quer, y Höhe über der Fahrbahn, z Station ab der vorderen Stoßstange.


## Sitz- oder Stehplatz. Bei Sitzen liegt [member point] unter der Sitzmitte, bei Stehplätzen
## zwischen den Füßen.
class Place:
	extends RefCounted
	var section: int
	var point: Vector3
	## Blickrichtung als Drehung um die Hochachse; 0 schaut nach vorn.
	var yaw: float = 0.0
	var is_seat: bool
	## Unter einer Halteschlaufe; sonst lehnt man an der Wand.
	var has_strap: bool
	## Wie ungern man hier steht, im Vergleich zu einem Sitz.
	var dislike: float = 0.0
	## Der Platz am Gang, an dem man vorbeimuss, und umgekehrt der Platz am Fenster dahinter.
	var beside: Place
	var window: Place
	var rider: Rider


## Teilstrecke in einem Wagenteil.
class Stretch:
	extends RefCounted
	var section: int
	var points: PackedVector3Array = []

	func _init(p_section: int, p_points: PackedVector3Array = []) -> void:
		section = p_section
		points = p_points


## So weit sitzt die Hüfte hinter der Sitzmitte.
const _SITTING_BACK: float = 0.045
const _SILL_X: float = 1.16
## Platz des Zahlenden neben der Kasse und des Nächsten in der Tür.
const _PAY_X: float = 0.36
const _NEXT_X: float = 1.0
const _LEFT_YAW: float = PI * 0.5
const _RIGHT_YAW: float = -PI * 0.5

var spec: BusSpec
var places: Array[Place] = []


static func create(p_spec: BusSpec) -> CabinMap:
	var map: CabinMap = CabinMap.new()
	map.spec = p_spec
	var seats: SeatPlan = SeatPlan.create(p_spec)
	map._add_seats(seats)
	if not map.is_coach():
		map.places.append_array(StandingRoom.create(p_spec, seats))
	return map


## Nachbarplätze verweisen aufeinander und hielten sich sonst nach der Fahrt gegenseitig im Speicher.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for place: Place in places:
			place.beside = null
			place.window = null


func is_coach() -> bool:
	return spec.id == BusSpec.Id.COACH


func _add_seats(plan: SeatPlan) -> void:
	var window: Place = null
	for seat: SeatPlan.Seat in plan.seats:
		# In der Mitte der letzten Reihe fehlt eine Lehne nach vorn; der Platz bleibt frei.
		if is_zero_approx(seat.place.x):
			continue
		var place: Place = Place.new()
		place.section = seat.section
		place.point = seat.place
		place.is_seat = true
		if not seat.is_aisle:
			window = null if _has_no_legroom(seat) else place
			if window == null:
				continue
		elif window != null:
			window.beside = place
			place.window = window
		places.append(place)


## Vor den Fensterplätzen über den Radkästen ist kein Platz für die Beine.
func _has_no_legroom(seat: SeatPlan.Seat) -> bool:
	const LEGS: float = 0.35
	if is_coach():
		return false
	var reach: float = spec.wheel_radius + BodyPlan.ARCH_GAP
	return spec.segments[seat.section].axles.any(func(axle: BusSpec.Axle) -> bool:
		return absf(axle.station - seat.place.z + LEGS) < reach
	)


## Freier Platz für einen Fahrgast. Wer früher aussteigt, bekommt den Platz am Gang; so muss nie
## jemand über einen anderen steigen.
func find_place(rider: Rider, shape: PersonShape, random: RandomNumberGenerator) -> Place:
	var best: Place = null
	var least: float = INF
	var is_old: bool = shape.age == PersonShape.Age.SENIOR
	for place: Place in places:
		if place.rider != null or (place.beside != null and place.beside.rider != null):
			continue
		var cost: float = place.point.z * (0.45 if is_old else 0.16) + random.randf() * 2.5
		cost += place.dislike + _misfit(place, shape)
		if place.window != null:
			if place.window.rider != null and place.window.rider.to < rider.to:
				continue
			cost += 3.0 if place.window.rider == null else 1.5
		if place.is_seat and place.point.y > spec.floor_height + 0.1:
			cost += 4.0 if is_old else 0.8
		if cost < least:
			least = cost
			best = place
	return best


## Wie schlecht ein Stehplatz zu jemandem passt: Kinder erreichen keine Schlaufe, und ein Rucksack
## stößt an die Wand oder an den, der dahinter steht.
static func _misfit(place: Place, shape: PersonShape) -> float:
	const OUT_OF_REACH: float = 12.0
	const PACK_IN_THE_WAY: float = 20.0
	if place.is_seat:
		return 0.0
	var result: float = 0.0
	if place.has_strap and not PersonClips.holds_strap(shape):
		result += OUT_OF_REACH
	var is_tight: bool = not place.has_strap or (place.window != null and place.window.rider != null)
	if is_tight and shape.bag == PersonShape.Bag.BACKPACK:
		result += PACK_IN_THE_WAY
	return result


func free_seats() -> int:
	return places.filter(func(place: Place) -> bool: return place.is_seat and place.rider == null).size()


func section_of(station: float) -> int:
	return spec.segment_of(station)


## Punkt im Bezugssystem eines Wagenteils.
func to_local(point: Vector3, section: int) -> Vector3:
	return Vector3(point.x, point.y, point.z - spec.segments[section].middle())


## Türschwelle auf Bodenhöhe des Einstiegs.
func sill(door: int) -> Vector3:
	var entry: BusSpec.Door = spec.doors[door]
	return Vector3(_SILL_X, maxf(entry.bottom, 0.0) if is_coach() else spec.floor_height, entry.station)


## Platz vor der Kasse, Blick nach links zum Fahrer.
func pay_point() -> Vector3:
	if is_coach():
		return Vector3(0.34, spec.driver_floor, spec.doors[0].station)
	return Vector3(_PAY_X, spec.floor_height, spec.doors[0].station + 0.03)


## Wo der Nächste schon im Bus wartet, bis die Kasse frei ist. Im Reisebus ist dort die Treppe.
func has_next_point() -> bool:
	return not is_coach()


func next_point() -> Vector3:
	return Vector3(_NEXT_X, spec.floor_height, spec.doors[0].station)


static func pay_yaw() -> float:
	return _LEFT_YAW


static func door_yaw() -> float:
	return _RIGHT_YAW


## Vom Zahltisch in den Gang.
func _way_from_desk() -> PackedVector3Array:
	if is_coach():
		return [
			Vector3(0.18, spec.driver_floor, 1.86), Vector3(0.04, 1.08, 2.09), Vector3(0.0, 1.215, 2.27),
			Vector3(0.0, spec.floor_height, 2.5),
		]
	return [Vector3(0.29, spec.floor_height, 2.06), Vector3(0.0, spec.floor_height, 2.55)]


## Vom Gang durch eine Tür bis auf die Schwelle.
func _way_to_door(door: int) -> PackedVector3Array:
	if door == 0:
		var way: PackedVector3Array = _way_from_desk()
		way.reverse()
		way.append(Vector3(0.42, pay_point().y, spec.doors[0].station))
		way.append(sill(0))
		return way
	var station: float = spec.doors[door].station
	return [Vector3(0.0, spec.floor_height, station), Vector3(0.24, spec.floor_height, station), sill(door)]


## Füße beim Hinsetzen, vor der Sitzfläche.
func seat_feet(place: Place, rig: PersonRig) -> Vector3:
	return place.point + Vector3(0.0, 0.0, _SITTING_BACK - PersonClips.seat_reach(rig))


## Vom Gang seitlich zwischen die Sitze.
func way_into_row(place: Place, rig: PersonRig) -> PackedVector3Array:
	var feet: Vector3 = seat_feet(place, rig)
	var side: float = signf(feet.x)
	return [
		Vector3(side * 0.22, spec.floor_height, feet.z), Vector3(side * 0.38, feet.y, feet.z), feet,
	]


## Stelle im Gang, an der man zu einem Platz abbiegt.
func aisle_point(place: Place, rig: PersonRig) -> Vector3:
	return Vector3(0.0, spec.floor_height, seat_feet(place, rig).z if place.is_seat else place.point.z)


## Weg vom Zahltisch bis in den Gang neben einem Platz.
func way_to_place(place: Place, rig: PersonRig) -> Array[Stretch]:
	var ways: Array[Stretch] = [Stretch.new(0, _way_from_desk())]
	_follow_aisle(ways, ways[0].points[-1].z, aisle_point(place, rig), place.section)
	return ways


## Weg aus dem Gang bis kurz vor eine Tür, von der Station [param from] in [param section].
func way_to_door(section: int, from: float, door: int) -> Array[Stretch]:
	var way: PackedVector3Array = _way_to_door(door)
	var ways: Array[Stretch] = [Stretch.new(section, [Vector3(0.0, spec.floor_height, from)])]
	_follow_aisle(ways, from, way[0], section_of(spec.doors[door].station))
	for index: int in range(1, way.size() - 1):
		ways[-1].points.append(way[index])
	return ways


## Weg im Gang bis zu einem Wartepunkt vor einer Tür.
func way_to_stand(section: int, from: float, door: int, stand: Vector3) -> Array[Stretch]:
	var ways: Array[Stretch] = [Stretch.new(section, [Vector3(0.0, spec.floor_height, from)])]
	_follow_aisle(ways, from, Vector3(0.0, spec.floor_height, stand.z), section_of(spec.doors[door].station))
	ways[-1].points.append(stand)
	return ways


## Wartepunkte im Gang vor einer Tür, unter den nächsten Schlaufen.
func door_stands(door: int) -> PackedVector3Array:
	const REACH: float = 0.62
	var station: float = spec.doors[door].station
	var result: PackedVector3Array = []
	for strap: float in InteriorMesher.strap_stations(spec, section_of(station)):
		var stand: Vector3 = StandingRoom.below_strap(spec, Vector3(InteriorMesher.RAIL_X, 0.0, strap), _RIGHT_YAW)
		if absf(stand.z - station) < REACH:
			result.append(stand)
	return result


## Standpunkt, von dem aus die rechte Hand den Knopf an der hinteren Türstange drückt.
func press_point(door: int, height: float) -> Vector3:
	var entry: BusSpec.Door = spec.doors[door]
	var button: Vector3 = Vector3(0.53, 0.0, entry.station + entry.width * 0.5 + 0.075)
	var reach: Vector3 = Basis(Vector3.UP, _RIGHT_YAW) * (PersonClips.PRESS_REACH * height)
	return Vector3(button.x - reach.x, spec.floor_height, button.z - reach.z)


## Geht im Gang weiter und wechselt an den Gelenken das Bezugssystem.
func _follow_aisle(ways: Array[Stretch], from: float, goal: Vector3, last: int) -> void:
	var section: int = ways[-1].section
	var step: int = signi(last - section)
	var at: float = from
	while section != last:
		var joint: BusSpec.Segment = spec.segments[maxi(section, section + step)]
		var pivot: Vector3 = Vector3(0.0, spec.floor_height, joint.joint_station)
		ways[-1].points.append(pivot)
		section += step
		ways.append(Stretch.new(section, [pivot]))
		at = pivot.z
	if absf(at - goal.z) > 0.01 or not is_zero_approx(goal.x):
		ways[-1].points.append(goal)
