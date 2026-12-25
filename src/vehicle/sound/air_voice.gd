class_name AirVoice
extends Node
## Druckluftanlage und Türen: Bremsen, Federspeicher, Lufttrockner, Absenkung.

const _PURGE_PAUSE: Vector2 = Vector2(55.0, 120.0)
## Laufzeit in den Klängen aus [AirSynth].
const _SWING_RUN: float = 1.95
const _PLUG_RUN: float = 3.15

var _bus: Bus
var _brakes: SoundSource
var _squeal: SoundSource
var _parking_set: SoundSource
var _parking_released: SoundSource
var _purge: SoundSource
var _kneeling: SoundSource
var _opening: Array[SoundSource] = []
var _closing: Array[SoundSource] = []
var _warnings: Array[SoundSource] = []

var _is_parked: bool = true
var _was_held: bool = false
var _was_wanted: Array[bool] = []
var _braked: float = 0.0
var _kneel: float = 0.0
var _until_purge: float = 30.0


static func create(bus: Bus) -> AirVoice:
	var voice: AirVoice = AirVoice.new()
	voice.name = "AirVoice"
	voice._bus = bus
	const OUTSIDE: StringName = SoundMixer.VEHICLE_OUTSIDE
	var front: BusSection = bus.sections[0]
	var rear_axle: Vector3 = Vector3(0.0, 0.4, front.local_z(front.segment.axles[-1].station))
	voice._brakes = SoundSource.create(front, rear_axle, SoundLibrary.BRAKE_RELEASE, OUTSIDE, 6.0)
	voice._squeal = SoundSource.create(front, rear_axle, SoundLibrary.BRAKE_SQUEAL, OUTSIDE, 6.0)
	voice._parking_set = SoundSource.create(front, rear_axle, SoundLibrary.PARKING_SET, OUTSIDE, 7.0)
	voice._parking_released = SoundSource.create(front, rear_axle, SoundLibrary.PARKING_RELEASED, OUTSIDE, 6.0)
	voice._purge = SoundSource.create(front, rear_axle, SoundLibrary.PURGE, OUTSIDE, 7.0)
	voice._kneeling = SoundSource.create(
		front, Vector3(1.1, 0.4, front.local_z(front.segment.axles[0].station)), SoundLibrary.AIR_FLOW, OUTSIDE, 5.0
	)
	var is_plug: bool = bus.spec.door_style == BusSpec.DoorStyle.PLUG
	for door: BusSpec.Door in bus.spec.doors:
		var section: BusSection = bus.sections[bus.spec.segment_of(door.station)]
		var at: Vector3 = Vector3(BusSpec.WIDTH * 0.5, 1.9, section.local_z(door.station))
		# Türen hört man innen wie außen ungedämpft: Sie sitzen in der Wand.
		voice._opening.append(SoundSource.create(
			section, at, SoundLibrary.PLUG_OPEN if is_plug else SoundLibrary.SWING_OPEN, SoundMixer.VEHICLE_DOORS, 4.0
		))
		voice._closing.append(SoundSource.create(
			section, at, SoundLibrary.PLUG_CLOSE if is_plug else SoundLibrary.SWING_CLOSE, SoundMixer.VEHICLE_DOORS, 4.0
		))
		voice._warnings.append(SoundSource.create(
			section, at, SoundLibrary.DOOR_WARNING, SoundMixer.VEHICLE_DOORS, 3.0
		))
	voice._was_wanted = bus.equipment.door_wanted.duplicate()
	return voice


func update(delta: float) -> void:
	_update_brakes(delta)
	_update_doors()
	var equipment: BusEquipment = _bus.equipment
	var flow: float = absf(equipment.kneel - _kneel) / maxf(delta, 0.0001)
	_kneeling.hold(minf(flow * 0.8, 0.3), 0.9 if equipment.kneel > _kneel else 1.25)
	_kneel = equipment.kneel


func _update_brakes(delta: float) -> void:
	var controls: BusControls = _bus.controls
	if controls.parking_brake != _is_parked:
		_is_parked = controls.parking_brake
		if _is_parked:
			_parking_set.strike(0.36)
		else:
			_parking_released.strike(0.27)
	# Beim Lösen zischt es umso lauter, je fester gebremst wurde.
	if controls.brake > 0.02:
		_braked = maxf(_braked, _bus.brake_pressure)
	elif _braked > 0.0:
		if _braked > 0.12:
			_brakes.strike(clampf(_braked * 0.36, 0.06, 0.3), randf_range(0.93, 1.08))
		_braked = 0.0
	if _bus.is_held_at_stop != _was_held:
		_was_held = _bus.is_held_at_stop
		if not _was_held:
			_brakes.strike(0.13, 1.15)
	var pace: float = absf(_bus.speed)
	var rub: float = smoothstep(0.15, 0.8, pace) * (1.0 - smoothstep(2.0, 4.5, pace))
	_squeal.hold(rub * smoothstep(0.15, 0.5, _bus.brake_pressure) * 0.05, 0.9 + 0.05 * pace)
	# Bremsen und Türen verbrauchen Luft; ist der Vorrat wieder voll, bläst der Trockner ab.
	_until_purge -= delta * (1.0 + 2.0 * _bus.brake_pressure)
	if _until_purge <= 0.0:
		_until_purge = randf_range(_PURGE_PAUSE.x, _PURGE_PAUSE.y)
		_purge.strike(0.26)


func _update_doors() -> void:
	var equipment: BusEquipment = _bus.equipment
	var is_plug: bool = _bus.spec.door_style == BusSpec.DoorStyle.PLUG
	var run: float = _PLUG_RUN if is_plug else _SWING_RUN
	for index: int in _was_wanted.size():
		var wanted: bool = equipment.door_wanted[index]
		if wanted == _was_wanted[index]:
			continue
		_was_wanted[index] = wanted
		var share: float = equipment.door_opening[index]
		var is_moved_by_hand: bool = _bus.is_frozen()
		_opening[index].stop()
		_closing[index].stop()
		if is_moved_by_hand:
			continue
		# Kehrt eine halb offene Tür um, beginnt der Klang mitten im Lauf.
		if wanted:
			_opening[index].strike(0.8, 1.0, share * run)
		else:
			_closing[index].strike(0.85, 1.0, (1.0 - share) * run)
			if not is_plug:
				_warnings[index].strike(0.3)
