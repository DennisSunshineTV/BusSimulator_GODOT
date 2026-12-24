class_name Cabin
extends RefCounted
## Der Bus aus Sicht der Fahrgäste: Plätze, Türen und die Bezugssysteme der Wagenteile.

const _OPEN: float = 0.9
const _STANDING_KMH: float = 0.8
## Abstand vor der Buswand, an dem man auf dem Gehweg steht.
const _OUTSIDE: float = 0.7

var bus: Bus
var map: CabinMap
## Bezugssystem außerhalb des Busses, in Weltkoordinaten.
var outside: Node3D


static func create(p_bus: Bus, p_outside: Node3D) -> Cabin:
	var cabin: Cabin = Cabin.new()
	cabin.bus = p_bus
	cabin.outside = p_outside
	cabin.map = CabinMap.create(p_bus.spec)
	return cabin


func frame(section: int) -> Node3D:
	return bus.sections[section] if bus.model == null else bus.model.bodies[section]


func is_standing() -> bool:
	return bus.speed_kmh() < _STANDING_KMH


func is_open(door: int) -> bool:
	return is_standing() and bus.equipment.door_opening[door] > _OPEN


## Geh-Abschnitte im Bus als Teilstrecken für den [Walker].
func legs(ways: Array[CabinMap.Stretch], speed: float) -> Array[Walker.Leg]:
	var result: Array[Walker.Leg] = []
	for way: CabinMap.Stretch in ways:
		result.append(leg(way.section, way.points, speed))
	return result


func leg(section: int, points: PackedVector3Array, speed: float, yaw: float = NAN) -> Walker.Leg:
	var local: PackedVector3Array = []
	for point: Vector3 in points:
		local.append(map.to_local(point, section))
	return Walker.Leg.new(frame(section), local, speed, yaw)


## Richtung von der Türseite weg, waagerecht.
func out(door: int) -> Vector3:
	var right: Vector3 = bus.sections[map.section_of(bus.spec.doors[door].station)].global_basis.x
	return Vector3(right.x, 0.0, right.z).normalized()


## Türmitte an der Buswand in Weltkoordinaten.
func door_place(door: int) -> Vector3:
	var station: float = bus.spec.doors[door].station
	var section: int = map.section_of(station)
	return bus.sections[section].global_transform * map.to_local(Vector3(BusSpec.WIDTH * 0.5, 0.0, station), section)


## Punkt auf dem Gehweg vor einer Tür, noch ohne Bodenhöhe.
func outside_door(door: int) -> Vector3:
	return door_place(door) + out(door) * _OUTSIDE


## Nächste Tür zum Aussteigen. Im Stadtbus steigt man hinten aus, solange dort offen ist.
func exit_door(section: int, station: float) -> int:
	var doors: Array[BusSpec.Door] = bus.spec.doors
	var best: int = 0
	var least: float = INF
	for door: int in doors.size():
		var cost: float = absf(doors[door].station - station) + 1.5 * absi(map.section_of(doors[door].station) - section)
		if door == 0 and not map.is_coach():
			cost += 9.0
		if is_standing() and not is_open(door) and _is_any_open():
			cost += 40.0
		if cost < least:
			least = cost
			best = door
	return best


func _is_any_open() -> bool:
	for door: int in bus.spec.doors.size():
		if is_open(door):
			return true
	return false


## Setzt oder stellt einen Menschen ohne Weg an eine Stelle im Bus.
func put(person: Person, section: int, point: Vector3, yaw: float) -> void:
	var parent: Node3D = frame(section)
	if person.get_parent() == null:
		parent.add_child(person)
	else:
		person.reparent(parent, false)
	person.transform = Transform3D(Basis(Vector3.UP, yaw), map.to_local(point, section))
	person.is_inside = true
