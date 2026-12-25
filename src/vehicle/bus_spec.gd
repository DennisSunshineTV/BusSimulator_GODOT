class_name BusSpec
extends RefCounted
## Technische Daten eines Busses. Längsmaße [code]station[/code] zählen in Metern ab der
## vordersten Stoßstangenkante nach hinten.

## Neue Busse nur hinten anfügen.
enum Id {
	SOLO, ARTICULATED, DOUBLE_ARTICULATED, COACH,
	SOLO_TWO_DOORS, ARTICULATED_THREE_DOORS, DOUBLE_ARTICULATED_FOUR_DOORS,
}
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
## Grundausführung desselben Bustyps; bei ihr selbst gleich [member id].
var type: Id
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
## Verschleißfreie Dauerbremse für lange Gefälle.
var has_retarder: bool = false
var max_steer_degrees: float = 50.0

var paint: Color
var accent: Color

const WIDTH: float = 2.55
const KEYS: PackedStringArray = [
	"solo", "gelenk", "doppelgelenk", "reise", "solo2", "gelenk3", "doppelgelenk4",
]


static func create(which: Id) -> BusSpec:
	return BusFleet.create(which)


static func all() -> Array[BusSpec]:
	var result: Array[BusSpec] = []
	for which: int in KEYS.size():
		result.append(create(which as Id))
	return result


## Grundausführung jedes Bustyps in der Reihenfolge der Auswahl.
static func types() -> Array[BusSpec]:
	return all().filter(func(spec: BusSpec) -> bool: return spec.id == spec.type)


## Alle Ausführungen eines Bustyps, die mit den meisten Türen zuerst.
static func versions_of(which: Id) -> Array[BusSpec]:
	return all().filter(func(spec: BusSpec) -> bool: return spec.type == which)


## Kennung aus der Kommandozeile oder den Einstellungen; -1, wenn unbekannt.
static func id_of(name: String) -> int:
	return KEYS.find(name)


## Name mit der Türzahl, falls es den Bustyp auch mit einer anderen gibt.
func title() -> String:
	return display_name if versions_of(type).size() < 2 else "%s, %d Türen" % [display_name, doors.size()]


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
