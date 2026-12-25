class_name CabinSounds
extends Node
## Geräusche der Fahrgäste: Gespräche, Schritte und der Fahrscheindrucker.

const SOUNDS: Array[StringName] = [
	SoundLibrary.MURMUR, SoundLibrary.STEP_INSIDE, SoundLibrary.STEP_OUTSIDE, SoundLibrary.TICKET,
]
const _STEP_LENGTH: float = 0.68
const _HEARING_DISTANCE: float = 14.0
const _VOICES: int = 6
## Ab so vielen Fahrgästen je Wagenteil wird das Gemurmel nicht mehr lauter.
const _FULL: float = 28.0

var _bus: Bus
var _passengers: Passengers
var _murmurs: Array[SoundSource] = []
var _printer: SoundSource
var _inside: Array[SoundSource] = []
var _outside: Array[SoundSource] = []
var _turn: int = 0
## Zurückgelegter Weg je Fahrgast seit dem letzten Schritt.
var _strides: Dictionary[Passenger, float] = {}


static func create(bus: Bus) -> CabinSounds:
	var sounds: CabinSounds = CabinSounds.new()
	sounds.name = "CabinSounds"
	sounds._bus = bus
	for section: BusSection in bus.sections:
		sounds._murmurs.append(SoundSource.create(
			section, Vector3(0.0, 1.7, 1.0), SoundLibrary.MURMUR, SoundMixer.VOICES, 3.5
		))
	var front: BusSection = bus.sections[0]
	var eye: Vector3 = bus.spec.driver_eye()
	sounds._printer = SoundSource.create(
		front, Vector3(eye.x + 0.6, eye.y - 0.4, front.local_z(eye.z - 0.3)), SoundLibrary.TICKET,
		SoundMixer.VEHICLE_INSIDE, 1.2
	)
	for _voice: int in _VOICES:
		sounds._inside.append(SoundSource.create(
			sounds, Vector3.ZERO, SoundLibrary.STEP_INSIDE, SoundMixer.VEHICLE_INSIDE, 1.5
		))
		sounds._outside.append(SoundSource.create(
			sounds, Vector3.ZERO, SoundLibrary.STEP_OUTSIDE, SoundMixer.NATURE_OUTSIDE, 1.5
		))
	return sounds


func follow(passengers: Passengers) -> void:
	_passengers = passengers
	_strides.clear()
	passengers.paid.connect(func(is_cash: bool) -> void: _printer.strike(0.45 if is_cash else 0.3))


func _process(delta: float) -> void:
	if _passengers == null:
		return
	var counts: PackedFloat32Array = []
	counts.resize(_murmurs.size())
	var camera: Camera3D = get_viewport().get_camera_3d()
	var ear: Vector3 = camera.global_position if camera != null else Vector3.INF
	var strides: Dictionary[Passenger, float] = {}
	for passenger: Passenger in _passengers.everyone():
		var is_aboard: bool = passenger.is_aboard()
		if is_aboard:
			counts[passenger.current_section()] += 1.0
		if not passenger.walker.is_walking():
			continue
		var stride: float = _strides.get(passenger, 0.0) + passenger.walker.pace * delta
		if stride > _STEP_LENGTH:
			stride -= _STEP_LENGTH
			var place: Vector3 = passenger.person.global_position
			if place.distance_to(ear) < _HEARING_DISTANCE:
				_step(place, is_aboard)
		strides[passenger] = stride
	_strides = strides
	for index: int in _murmurs.size():
		# Ein Einzelner führt kein Gespräch.
		var share: float = clampf((counts[index] - 1.0) / _FULL, 0.0, 1.0)
		_murmurs[index].hold(sqrt(share) * 0.4)


func _step(place: Vector3, is_inside: bool) -> void:
	_turn = (_turn + 1) % _VOICES
	var source: SoundSource = _inside[_turn] if is_inside else _outside[_turn]
	source.global_position = place
	source.strike(randf_range(0.16, 0.26), randf_range(0.88, 1.14))
