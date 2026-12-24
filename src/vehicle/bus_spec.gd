class_name BusSpec
extends RefCounted
## Technische Daten eines Busses. Längsmaße [code]station[/code] zählen in Metern ab der
## vordersten Stoßstangenkante nach hinten.

enum Id { SOLO, ARTICULATED, DOUBLE_ARTICULATED, COACH }
enum DoorStyle { SWING, PLUG }
enum Drive { DIESEL, ELECTRIC }


class Axle:
	extends RefCounted
	var station: float
	## Lenkt nach Ackermann mit dem Lenkrad.
	var steered: bool = false
	## Lenkt mit diesem Anteil des Knickwinkels zum Vorderwagen.
	var follow_ratio: float = 0.0
	var driven: bool = false
	var twin_tires: bool = false

	func _init(p_station: float) -> void:
		station = p_station


class Segment:
	extends RefCounted
	## Wagenkasten von/bis; dazwischen liegt der Faltenbalg.
	var front: float
	var back: float
	var mass: float
	var center_station: float
	var axles: Array[Axle] = []
	## Drehpunkt zum vorherigen Wagenteil, negativ beim Vorderwagen.
	var joint_station: float = -1.0

	func middle() -> float:
		return (front + back) * 0.5


class Door:
	extends RefCounted
	var station: float
	var width: float
	var leaves: int
	var bottom: float = 0.34
	var top: float = 2.42


var id: Id
var key: String
var display_name: String
var description: String
var length: float
var height: float = 3.12
var seats: int
var standing: int
var power_kw: float
## Energieinhalt von Tank (300 Liter Diesel) oder Akku.
var energy_kwh: float = 2940.0
var top_speed_kmh: float
var drive: Drive = Drive.DIESEL
var drive_label: String

var segments: Array[Segment] = []
var doors: Array[Door] = []
var door_style: DoorStyle = DoorStyle.SWING

var wheel_radius: float = 0.478
var track: float = 2.1
var floor_height: float = 0.36
var driver_floor: float = 0.56
var window_bottom: float = 1.02
var window_top: float = 2.46
var center_height: float = 1.15
var kneeling: float = 0.07

var peak_torque: float = 1200.0
var gears: PackedFloat32Array = [3.36, 1.91, 1.42, 1.0, 0.72, 0.62]
var final_drive: float = 5.74
var max_steer_degrees: float = 46.0

var paint: Color
var accent: Color

const WIDTH: float = 2.55
const KEYS: PackedStringArray = ["solo", "gelenk", "doppelgelenk", "reise"]


static func all() -> Array[BusSpec]:
	return [_solo(), _articulated(), _double_articulated(), _coach()]


static func create(which: Id) -> BusSpec:
	return all()[which]


## Kennung aus der Kommandozeile oder den Einstellungen; -1, wenn unbekannt.
static func id_of(name: String) -> int:
	return KEYS.find(name)


func total_mass() -> float:
	var total: float = 0.0
	for segment: Segment in segments:
		total += segment.mass
	return total


func axles() -> Array[Axle]:
	var result: Array[Axle] = []
	for segment: Segment in segments:
		result.append_array(segment.axles)
	return result


## Achsabstand der Lenkgeometrie: Vorderachse bis erste nicht mitlenkende Achse.
func steering_base() -> float:
	return fixed_axle_station() - segments[0].axles[0].station


## Augenpunkt des Fahrers: x quer, y Höhe, z Station.
func driver_eye() -> Vector3:
	return Vector3(-0.62, driver_floor + 1.25, 1.55)


func fixed_axle_station() -> float:
	for axle: Axle in segments[0].axles:
		if not axle.steered:
			return axle.station
	return segments[0].axles[-1].station


func segment_of(station: float) -> int:
	for index: int in segments.size():
		if station <= segments[index].back:
			return index
	return segments.size() - 1


static func _new(p_id: Id, p_name: String, p_length: float) -> BusSpec:
	var spec: BusSpec = BusSpec.new()
	spec.id = p_id
	spec.key = KEYS[p_id]
	spec.display_name = p_name
	spec.length = p_length
	return spec


func _add_segment(front: float, back: float, mass: float, center: float, joint: float = -1.0) -> Segment:
	var segment: Segment = Segment.new()
	segment.front = front
	segment.back = back
	segment.mass = mass
	segment.center_station = center
	segment.joint_station = joint
	segments.append(segment)
	return segment


static func _steer_axle(station: float) -> Axle:
	var axle: Axle = Axle.new(station)
	axle.steered = true
	return axle


static func _drive_axle(station: float) -> Axle:
	var axle: Axle = Axle.new(station)
	axle.driven = true
	axle.twin_tires = true
	return axle


static func _plain_axle(station: float, follow: float = 0.0) -> Axle:
	var axle: Axle = Axle.new(station)
	axle.follow_ratio = follow
	axle.twin_tires = follow == 0.0
	return axle


func _add_door(station: float, width: float = 1.25, leaves: int = 2) -> Door:
	var door: Door = Door.new()
	door.station = station
	door.width = width
	door.leaves = leaves
	doors.append(door)
	return door


static func _solo() -> BusSpec:
	var spec: BusSpec = _new(Id.SOLO, "Normalbus", 12.0)
	spec.description = "Der Alleskönner im Ortsverkehr: wendig, durchgehend niederflurig, drei Türen."
	spec.seats = 27
	spec.standing = 62
	spec.power_kw = 220.0
	spec.top_speed_kmh = 85.0
	spec.drive_label = "Diesel, 6-Gang-Automatik"
	var body: Segment = spec._add_segment(0.0, 12.0, 12000.0, 6.7)
	body.axles = [_steer_axle(2.75), _drive_axle(8.75)]
	spec._add_door(1.36)
	spec._add_door(5.9)
	spec._add_door(10.38)
	spec.paint = Color(0.9, 0.9, 0.88)
	spec.accent = Color(0.02, 0.33, 0.58)
	return spec


static func _articulated() -> BusSpec:
	var spec: BusSpec = _new(Id.ARTICULATED, "Gelenkbus", 18.0)
	spec.description = "Für volle Linien: Der Motor im Heck schiebt, das Gelenk dämpft gegen Einknicken."
	spec.seats = 41
	spec.standing = 101
	spec.power_kw = 265.0
	spec.top_speed_kmh = 85.0
	spec.drive_label = "Diesel, 6-Gang-Automatik"
	spec.peak_torque = 1600.0
	spec.max_steer_degrees = 39.5
	var front: Segment = spec._add_segment(0.0, 9.7, 9400.0, 5.7)
	front.axles = [_steer_axle(2.75), _plain_axle(8.65)]
	var rear: Segment = spec._add_segment(11.0, 18.0, 8300.0, 14.35, 10.35)
	rear.axles = [_drive_axle(14.6)]
	spec._add_door(1.36)
	spec._add_door(5.9)
	spec._add_door(12.35)
	spec._add_door(16.45)
	spec.paint = Color(0.9, 0.9, 0.88)
	spec.accent = Color(0.72, 0.07, 0.09)
	return spec


static func _double_articulated() -> BusSpec:
	var spec: BusSpec = _new(Id.DOUBLE_ARTICULATED, "Doppelgelenkbus", 24.0)
	spec.description = "24 Meter mit zwei Gelenken. Elektroantrieb auf zwei Achsen, die letzte Achse lenkt mit."
	spec.seats = 49
	spec.standing = 128
	spec.power_kw = 320.0
	spec.top_speed_kmh = 80.0
	spec.drive = Drive.ELECTRIC
	spec.energy_kwh = 560.0
	spec.max_steer_degrees = 34.0
	spec.drive_label = "Elektrisch, zwei Antriebsachsen"
	var front: Segment = spec._add_segment(0.0, 8.9, 9000.0, 5.3)
	front.axles = [_steer_axle(2.75), _drive_axle(7.95)]
	var middle: Segment = spec._add_segment(10.2, 15.2, 7400.0, 13.1, 9.55)
	middle.axles = [_drive_axle(13.9)]
	var rear: Segment = spec._add_segment(16.5, 24.0, 7800.0, 20.0, 15.85)
	rear.axles = [_plain_axle(20.4, 0.45)]
	spec._add_door(1.36)
	spec._add_door(5.35)
	spec._add_door(11.55)
	spec._add_door(18.1)
	spec._add_door(22.3)
	spec.paint = Color(0.88, 0.9, 0.9)
	spec.accent = Color(0.05, 0.42, 0.24)
	return spec


static func _coach() -> BusSpec:
	var spec: BusSpec = _new(Id.COACH, "Reisebus", 13.1)
	spec.description = "Hochdecker für weite Strecken: drei Achsen, viel Drehmoment, 100 km/h."
	spec.height = 3.75
	spec.seats = 45
	spec.standing = 0
	spec.power_kw = 335.0
	spec.energy_kwh = 4700.0
	spec.top_speed_kmh = 100.0
	spec.drive_label = "Diesel, Automatik, Retarder"
	spec.peak_torque = 2100.0
	spec.final_drive = 4.1
	spec.wheel_radius = 0.52
	spec.floor_height = 1.35
	spec.driver_floor = 0.95
	spec.window_bottom = 1.95
	spec.window_top = 3.2
	spec.center_height = 1.35
	spec.max_steer_degrees = 47.0
	spec.door_style = DoorStyle.PLUG
	var body: Segment = spec._add_segment(0.0, 13.1, 16500.0, 7.0)
	var tag: Axle = _steer_axle(10.35)
	body.axles = [_steer_axle(2.85), _drive_axle(9.0), tag]
	spec._add_door(1.32, 0.86, 1).top = 2.75
	spec._add_door(6.7, 0.8, 1).top = 2.3
	spec.paint = Color(0.07, 0.13, 0.24)
	spec.accent = Color(0.8, 0.62, 0.2)
	return spec
