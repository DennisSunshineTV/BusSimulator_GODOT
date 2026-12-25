class_name CockpitVoice
extends Node
## Fahrerplatz: Blinkrelais, Schalter, Wischer, Haltewunsch, Hupe und Rückfahrwarner.

var _bus: Bus
var _relay_on: SoundSource
var _relay_off: SoundSource
var _switch: SoundSource
var _wet_wiper: SoundSource
var _dry_wiper: SoundSource
var _chime: SoundSource
var _horn: SoundSource
var _reverse: SoundSource
var _fan: SoundSource

var _was_lit: bool = false
var _stroke: float = 1.0
var _switches: PackedInt32Array = []
var _horn_level: float = 0.0


static func create(bus: Bus) -> CockpitVoice:
	var voice: CockpitVoice = CockpitVoice.new()
	voice.name = "CockpitVoice"
	voice._bus = bus
	const INSIDE: StringName = SoundMixer.VEHICLE_INSIDE
	const OUTSIDE: StringName = SoundMixer.VEHICLE_OUTSIDE
	var front: BusSection = bus.sections[0]
	var eye: Vector3 = bus.spec.driver_eye()
	var board: Vector3 = Vector3(eye.x, eye.y - 0.5, front.local_z(eye.z - 0.7))
	var glass: Vector3 = Vector3(0.0, eye.y, front.local_z(0.25))
	voice._relay_on = SoundSource.create(front, board, SoundLibrary.RELAY_ON, INSIDE, 1.0)
	voice._relay_off = SoundSource.create(front, board, SoundLibrary.RELAY_OFF, INSIDE, 1.0)
	voice._switch = SoundSource.create(front, board, SoundLibrary.SWITCH, INSIDE, 1.0)
	voice._wet_wiper = SoundSource.create(front, glass, SoundLibrary.WIPER_WET, INSIDE, 1.6)
	voice._dry_wiper = SoundSource.create(front, glass, SoundLibrary.WIPER_DRY, INSIDE, 1.6)
	voice._chime = SoundSource.create(front, Vector3(0.0, 2.2, board.z + 1.0), SoundLibrary.STOP_REQUEST, INSIDE, 2.5)
	voice._fan = SoundSource.create(front, Vector3(0.0, 1.0, glass.z), SoundLibrary.AUXILIARIES, INSIDE, 1.6)
	voice._horn = SoundSource.create(front, Vector3(0.0, 0.7, front.local_z(0.1)), SoundLibrary.HORN, OUTSIDE, 12.0)
	var tail: BusSection = bus.sections[-1]
	voice._reverse = SoundSource.create(
		tail, Vector3(0.0, 0.8, tail.local_z(tail.segment.back)), SoundLibrary.REVERSE_WARNING, OUTSIDE, 6.0
	)
	bus.equipment.stop_requested.connect(func() -> void: voice._chime.strike(0.6))
	voice._switches = voice._read_switches()
	return voice


func update(delta: float) -> void:
	var equipment: BusEquipment = _bus.equipment
	_fan.hold(0.16, 1.2)
	var is_lit: bool = equipment.is_left_lit() or equipment.is_right_lit()
	if is_lit != _was_lit:
		_was_lit = is_lit
		if is_lit:
			_relay_on.strike(0.4)
		else:
			_relay_off.strike(0.34)
	var switches: PackedInt32Array = _read_switches()
	if switches != _switches:
		_switches = switches
		_switch.strike(0.45, randf_range(0.94, 1.08))
	_update_wipers(equipment.wipers)
	_horn_level = move_toward(_horn_level, 1.0 if _bus.controls.horn else 0.0, delta / 0.035)
	_horn.hold(_horn_level * 0.6)
	_reverse.hold(0.18 if _bus.powertrain.selector == Powertrain.Selector.REVERSE else 0.0)


## Stellung aller Schalter, die beim Bedienen klicken. Was sich von selbst schaltet, bleibt still.
func _read_switches() -> PackedInt32Array:
	var equipment: BusEquipment = _bus.equipment
	var lights: int = 0
	if not equipment.is_light_automatic:
		lights = 1 + int(equipment.low_beam) + 2 * int(equipment.cabin_light)
	return [
		lights, equipment.wipers.mode, equipment.indicator, _bus.powertrain.selector,
		int(_bus.controls.stop_brake), int(_bus.controls.parking_brake), int(equipment.kneel_wanted),
	]


func _update_wipers(wipers: WiperDrive) -> void:
	# Jede Fahrt über die Scheibe klingt einmal, hin wie zurück.
	var is_moving: bool = wipers.progress > 0.0 and wipers.progress < 1.0
	var stroke: float = wipers.direction if is_moving else 0.0
	if stroke != 0.0 and stroke != _stroke:
		var is_dry: bool = wipers.water < 0.06
		var source: SoundSource = _dry_wiper if is_dry else _wet_wiper
		source.strike(0.4 if is_dry else 0.3, 0.95 / wipers.stroke_seconds)
	_stroke = stroke
