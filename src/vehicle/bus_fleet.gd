class_name BusFleet
extends RefCounted
## Fuhrpark: legt die technischen Daten aller Busse an.
##
## Jeder Bustyp hat eine Grundausführung. Manche gibt es zusätzlich ohne die hinterste Tür; dort
## stehen dann Sitze. Fenster, Sitzplan, Laufwege und Taster folgen von selbst der Türliste.

## Um so viel ist eine Tür samt Antrieb schwerer als Wand, Fenster und Sitze an ihrer Stelle.
const _DOOR_EXTRA_MASS: float = 90.0


static func create(which: BusSpec.Id) -> BusSpec:
	match which:
		BusSpec.Id.SOLO_TWO_DOORS:
			return _without_rear_door(which, _solo(), 29, 57)
		BusSpec.Id.ARTICULATED_THREE_DOORS:
			return _without_rear_door(which, _articulated(), 45, 91)
		BusSpec.Id.DOUBLE_ARTICULATED_FOUR_DOORS:
			return _without_rear_door(which, _double_articulated(), 53, 118)
		BusSpec.Id.ARTICULATED:
			return _articulated()
		BusSpec.Id.DOUBLE_ARTICULATED:
			return _double_articulated()
		BusSpec.Id.COACH:
			return _coach()
	return _solo()


static func _without_rear_door(which: BusSpec.Id, spec: BusSpec, seats: int, standing: int) -> BusSpec:
	spec.id = which
	spec.key = BusSpec.KEYS[which]
	spec.doors.pop_back()
	spec.segments[-1].mass -= _DOOR_EXTRA_MASS
	spec.description += " Ohne die hinterste Tür, dafür mit %d Sitzplätzen mehr." % (seats - spec.seats)
	spec.seats = seats
	spec.standing = standing
	return spec


static func _new(p_id: BusSpec.Id, p_name: String, p_length: float) -> BusSpec:
	var spec: BusSpec = BusSpec.new()
	spec.id = p_id
	spec.type = p_id
	spec.key = BusSpec.KEYS[p_id]
	spec.display_name = p_name
	spec.length = p_length
	return spec


static func _add_segment(spec: BusSpec, front: float, back: float, mass: float, center: float, joint: float = -1.0) -> BusSpec.Segment:
	var segment: BusSpec.Segment = BusSpec.Segment.new()
	segment.front = front
	segment.back = back
	segment.mass = mass
	segment.center_station = center
	segment.joint_station = joint
	spec.segments.append(segment)
	return segment


static func _steer_axle(station: float) -> BusSpec.Axle:
	var axle: BusSpec.Axle = BusSpec.Axle.new(station)
	axle.steered = true
	return axle


static func _drive_axle(station: float) -> BusSpec.Axle:
	var axle: BusSpec.Axle = BusSpec.Axle.new(station)
	axle.driven = true
	axle.twin_tires = true
	return axle


static func _plain_axle(station: float, follow: float = 0.0) -> BusSpec.Axle:
	var axle: BusSpec.Axle = BusSpec.Axle.new(station)
	axle.follow_ratio = follow
	axle.twin_tires = follow == 0.0
	return axle


static func _add_door(spec: BusSpec, station: float, width: float = 1.25, leaves: int = 2) -> BusSpec.Door:
	var door: BusSpec.Door = BusSpec.Door.new()
	door.station = station
	door.width = width
	door.leaves = leaves
	spec.doors.append(door)
	return door


static func _solo() -> BusSpec:
	var spec: BusSpec = _new(BusSpec.Id.SOLO, "Normalbus", 12.0)
	spec.description = "Der Alleskönner im Ortsverkehr: wendig und durchgehend niederflurig."
	spec.seats = 27
	spec.standing = 62
	spec.power_kw = 220.0
	spec.top_speed_kmh = 85.0
	spec.drive_label = "Diesel, 6-Gang-Automatik"
	var body: BusSpec.Segment = _add_segment(spec, 0.0, 12.0, 12000.0, 6.7)
	body.axles = [_steer_axle(2.75), _drive_axle(8.75)]
	_add_door(spec, 1.36)
	_add_door(spec, 5.9)
	_add_door(spec, 10.38)
	spec.paint = Color(0.9, 0.9, 0.88)
	spec.accent = Color(0.02, 0.33, 0.58)
	return spec


static func _articulated() -> BusSpec:
	var spec: BusSpec = _new(BusSpec.Id.ARTICULATED, "Gelenkbus", 18.0)
	spec.description = "Für volle Linien: Der Motor im Heck schiebt, das Gelenk dämpft gegen Einknicken."
	spec.seats = 41
	spec.standing = 101
	spec.power_kw = 265.0
	spec.top_speed_kmh = 85.0
	spec.drive_label = "Diesel, 6-Gang-Automatik"
	spec.peak_torque = 1600.0
	spec.max_steer_degrees = 42.0
	var front: BusSpec.Segment = _add_segment(spec, 0.0, 9.7, 9400.0, 5.7)
	front.axles = [_steer_axle(2.75), _plain_axle(8.65)]
	var rear: BusSpec.Segment = _add_segment(spec, 11.0, 18.0, 8300.0, 14.35, 10.35)
	rear.axles = [_drive_axle(14.6)]
	_add_door(spec, 1.36)
	_add_door(spec, 5.9)
	_add_door(spec, 12.35)
	_add_door(spec, 16.45)
	spec.paint = Color(0.9, 0.9, 0.88)
	spec.accent = Color(0.72, 0.07, 0.09)
	return spec


static func _double_articulated() -> BusSpec:
	var spec: BusSpec = _new(BusSpec.Id.DOUBLE_ARTICULATED, "Doppelgelenkbus", 24.0)
	spec.description = "24 Meter mit zwei Gelenken. Elektroantrieb auf zwei Achsen, die letzte Achse lenkt mit."
	spec.seats = 49
	spec.standing = 128
	spec.power_kw = 320.0
	spec.top_speed_kmh = 80.0
	spec.drive = BusSpec.Drive.ELECTRIC
	spec.energy_kwh = 560.0
	spec.max_steer_degrees = 38.0
	spec.drive_label = "Elektrisch, zwei Antriebsachsen"
	var front: BusSpec.Segment = _add_segment(spec, 0.0, 8.9, 9000.0, 5.3)
	front.axles = [_steer_axle(2.75), _drive_axle(7.95)]
	var middle: BusSpec.Segment = _add_segment(spec, 10.2, 15.2, 7400.0, 13.1, 9.55)
	middle.axles = [_drive_axle(13.9)]
	var rear: BusSpec.Segment = _add_segment(spec, 16.5, 24.0, 7800.0, 20.0, 15.85)
	rear.axles = [_plain_axle(20.4, 0.45)]
	_add_door(spec, 1.36)
	_add_door(spec, 5.35)
	_add_door(spec, 11.55)
	_add_door(spec, 18.1)
	_add_door(spec, 22.3)
	spec.paint = Color(0.88, 0.9, 0.9)
	spec.accent = Color(0.05, 0.42, 0.24)
	return spec


static func _coach() -> BusSpec:
	var spec: BusSpec = _new(BusSpec.Id.COACH, "Reisebus", 13.1)
	spec.description = "Hochdecker für weite Strecken: drei Achsen, viel Drehmoment, 100 km/h."
	spec.height = 3.75
	spec.seats = 45
	spec.standing = 0
	spec.power_kw = 335.0
	spec.energy_kwh = 4700.0
	spec.top_speed_kmh = 100.0
	spec.drive_label = "Diesel, Automatik, Retarder"
	spec.has_retarder = true
	spec.peak_torque = 2100.0
	spec.final_drive = 4.1
	spec.wheel_radius = 0.52
	spec.floor_height = 1.35
	spec.driver_floor = 0.95
	spec.window_bottom = 1.95
	spec.window_top = 3.2
	spec.center_height = 1.35
	spec.max_steer_degrees = 51.0
	spec.door_style = BusSpec.DoorStyle.PLUG
	var body: BusSpec.Segment = _add_segment(spec, 0.0, 13.1, 16500.0, 7.0)
	var tag: BusSpec.Axle = _steer_axle(10.35)
	body.axles = [_steer_axle(2.85), _drive_axle(9.0), tag]
	_add_door(spec, 1.32, 0.86, 1).top = 2.75
	_add_door(spec, 6.7, 0.8, 1).top = 2.3
	spec.paint = Color(0.07, 0.13, 0.24)
	spec.accent = Color(0.8, 0.62, 0.2)
	return spec
