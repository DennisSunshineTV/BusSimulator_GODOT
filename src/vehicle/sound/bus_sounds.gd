class_name BusSounds
extends Node
## Alle Geräusche des Busses. Liest nur seinen Zustand; der Bus selbst weiß nichts vom Ton.

const _FADE_SECONDS: float = 0.12
const _CRASH_JUMP: float = 0.45

var bus: Bus

var _engine: EngineVoice
var _motor: MotorVoice
var _retarder: SoundSource
var _airstream: SoundSource
var _crash: SoundSource
var _rolling: Array[RollingVoice] = []
var _air: AirVoice
var _cockpit: CockpitVoice
var _roof: Array[AudioStreamPlayer] = []
var _inside: float = 0.0
var _velocities: PackedVector3Array = []
var _since_crash: float = 1.0


## Kennungen aller Klänge, die dieser Bus braucht.
static func needed(spec: BusSpec) -> Array[StringName]:
	var result: Array[StringName] = [
		SoundLibrary.ROAD_DRY, SoundLibrary.ROAD_WET, SoundLibrary.ROAD_GRAVEL, SoundLibrary.ROAD_SNOW,
		SoundLibrary.AIRSTREAM, SoundLibrary.RATTLE, SoundLibrary.BUMP, SoundLibrary.CRASH,
		SoundLibrary.BRAKE_RELEASE, SoundLibrary.BRAKE_SQUEAL, SoundLibrary.PARKING_SET,
		SoundLibrary.PARKING_RELEASED, SoundLibrary.PURGE, SoundLibrary.AIR_FLOW, SoundLibrary.DOOR_WARNING,
		SoundLibrary.REVERSE_WARNING, SoundLibrary.STOP_REQUEST, SoundLibrary.HORN, SoundLibrary.RELAY_ON,
		SoundLibrary.RELAY_OFF, SoundLibrary.SWITCH, SoundLibrary.WIPER_WET, SoundLibrary.WIPER_DRY,
		SoundLibrary.RAIN_ROOF, SoundLibrary.DOWNPOUR_ROOF, SoundLibrary.AUXILIARIES,
	]
	if spec.drive == BusSpec.Drive.ELECTRIC:
		result.append_array([SoundLibrary.MOTOR, SoundLibrary.INVERTER] as Array[StringName])
	else:
		for step: int in EngineSynth.RPMS.size():
			result.append(SoundLibrary.diesel(_engine_size(spec), step, true))
			result.append(SoundLibrary.diesel(_engine_size(spec), step, false))
	if spec.has_retarder:
		result.append(SoundLibrary.RETARDER)
	if spec.door_style == BusSpec.DoorStyle.PLUG:
		result.append_array([SoundLibrary.PLUG_OPEN, SoundLibrary.PLUG_CLOSE] as Array[StringName])
	else:
		result.append_array([SoundLibrary.SWING_OPEN, SoundLibrary.SWING_CLOSE] as Array[StringName])
	return result


static func _engine_size(spec: BusSpec) -> EngineSynth.Size:
	const LARGE_TORQUE: float = 1900.0
	return EngineSynth.Size.COACH if spec.peak_torque > LARGE_TORQUE else EngineSynth.Size.CITY


## Hängt die Klangquellen an die Wagenteile; der Bus muss im Baum sein.
static func create(p_bus: Bus) -> BusSounds:
	var sounds: BusSounds = BusSounds.new()
	sounds.name = "BusSounds"
	sounds.bus = p_bus
	# Nach der Kamera, damit der Ort des Zuhörers stimmt.
	sounds.process_priority = 20
	sounds._add_drive()
	var front: BusSection = p_bus.sections[0]
	sounds._airstream = SoundSource.create(
		front, Vector3(0.0, 2.4, front.local_z(0.4)), SoundLibrary.AIRSTREAM, SoundMixer.VEHICLE_OUTSIDE, 5.0
	)
	sounds._crash = SoundSource.create(front, Vector3(0.0, 1.0, 0.0), SoundLibrary.CRASH, SoundMixer.VEHICLE_DOORS, 10.0)
	for section: BusSection in p_bus.sections:
		var rolling: RollingVoice = RollingVoice.create(section)
		sounds._rolling.append(rolling)
		sounds.add_child(rolling)
	sounds._velocities.resize(p_bus.sections.size())
	sounds._air = AirVoice.create(p_bus)
	sounds.add_child(sounds._air)
	sounds._cockpit = CockpitVoice.create(p_bus)
	sounds.add_child(sounds._cockpit)
	for id: StringName in [SoundLibrary.RAIN_ROOF, SoundLibrary.DOWNPOUR_ROOF] as Array[StringName]:
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.stream = SoundLibrary.stream(id)
		player.bus = SoundMixer.NATURE_INSIDE
		sounds.add_child(player)
		sounds._roof.append(player)
	return sounds


## Der Motor sitzt im Heck, der Elektromotor an der angetriebenen Achse.
func _add_drive() -> void:
	const FROM_REAR: float = 1.1
	var tail: BusSection = bus.sections[-1]
	if not bus.powertrain.is_electric():
		_engine = EngineVoice.create(_engine_size(bus.spec))
		_engine.position = Vector3(0.0, 0.8, tail.local_z(tail.segment.back - FROM_REAR))
		tail.add_child(_engine)
	else:
		for section: BusSection in bus.sections:
			for axle: BusSpec.Axle in section.segment.axles:
				if axle.driven and _motor == null:
					_motor = MotorVoice.create()
					_motor.position = Vector3(0.0, 0.5, section.local_z(axle.station))
					section.add_child(_motor)
	if bus.spec.has_retarder:
		_retarder = SoundSource.create(
			tail, Vector3(0.0, 0.6, tail.local_z(tail.segment.back - 2.5)), SoundLibrary.RETARDER,
			SoundMixer.VEHICLE_OUTSIDE, 7.0
		)


func _physics_process(delta: float) -> void:
	_since_crash += delta
	var is_held: bool = bus.is_frozen()
	for index: int in bus.sections.size():
		var velocity: Vector3 = bus.sections[index].linear_velocity
		var jump: Vector3 = velocity - _velocities[index]
		_velocities[index] = velocity
		if is_held:
			continue
		_rolling[index].feel(delta)
		var strength: float = Vector2(jump.x, jump.z).length()
		if strength > _CRASH_JUMP and _since_crash > 0.5:
			_since_crash = 0.0
			_crash.strike(clampf(strength * 0.35, 0.15, 1.0), randf_range(0.9, 1.1))


func _process(delta: float) -> void:
	_listen(delta)
	var drive: Powertrain = bus.powertrain
	if _engine != null:
		_engine.update(drive.rpm, drive.load_share, delta)
	if _motor != null:
		_motor.update(bus.speed, drive.load_share, delta)
	if _retarder != null:
		_retarder.hold(drive.retarder * 0.5, 0.6 + absf(bus.speed) * 0.03)
	_airstream.hold(clampf(absf(bus.speed) / 27.0, 0.0, 1.2) ** 2.0 * 0.7, 0.8 + absf(bus.speed) * 0.014)
	for rolling: RollingVoice in _rolling:
		rolling.update(delta)
	_air.update(delta)
	_cockpit.update(delta)
	var rain: float = Atmosphere.weather.rain
	var heavy: float = smoothstep(0.45, 1.0, rain)
	_hold(_roof[0], sqrt(minf(rain * 2.0, 1.0)) * (1.0 - heavy) * 0.7)
	_hold(_roof[1], heavy * 0.9)


static func _hold(player: AudioStreamPlayer, level: float) -> void:
	player.volume_db = linear_to_db(maxf(level, 0.0001))
	if level > 0.002 and not player.playing:
		player.play(randf() * 4.0)
	elif level <= 0.002 and player.playing:
		player.stop()


## Hört die Kamera im Bus zu, trennen Wände und Türen sie von draußen.
func _listen(delta: float) -> void:
	var camera: Camera3D = bus.get_viewport().get_camera_3d()
	if camera == null:
		return
	var wanted: float = 1.0 if contains(camera.global_position) else 0.0
	_inside = move_toward(_inside, wanted, delta / _FADE_SECONDS)
	var open: float = 0.0
	for opening: float in bus.equipment.door_opening:
		open = maxf(open, opening)
	SoundMixer.set_listener(_inside, open)


## Ob ein Punkt im Innenraum liegt.
func contains(place: Vector3) -> bool:
	for section: BusSection in bus.sections:
		var local: Vector3 = section.global_transform.affine_inverse() * place
		var half: float = (section.segment.back - section.segment.front) * 0.5 + 0.4
		if absf(local.x) < BusSpec.WIDTH * 0.5 and absf(local.z) < half and local.y > 0.2 and local.y < bus.spec.height:
			return true
	return false


func _exit_tree() -> void:
	SoundMixer.set_listener(0.0, 0.0)
