class_name MotorVoice
extends Node3D
## Klang des Elektroantriebs: Singen der Getriebe mit dem Tempo, Pfeifen beim Anfahren, Lüfter.

const _LOAD_SECONDS: float = 0.1

var _motor: SoundSource
var _inverter: SoundSource
var _fans: SoundSource
var _load: float = 0.0


static func create() -> MotorVoice:
	var voice: MotorVoice = MotorVoice.new()
	voice.name = "MotorVoice"
	voice._motor = SoundSource.create(voice, Vector3.ZERO, SoundLibrary.MOTOR, SoundMixer.VEHICLE_OUTSIDE, 7.0)
	voice._inverter = SoundSource.create(voice, Vector3.ZERO, SoundLibrary.INVERTER, SoundMixer.VEHICLE_OUTSIDE, 6.0)
	voice._fans = SoundSource.create(
		voice, Vector3(0.0, 2.2, 0.0), SoundLibrary.AUXILIARIES, SoundMixer.VEHICLE_OUTSIDE, 6.0
	)
	return voice


## [param load_share] ist negativ, wenn der Motor bremst und lädt.
func update(speed: float, load_share: float, delta: float) -> void:
	var pull: float = clampf(absf(load_share), 0.0, 1.0)
	_load = lerpf(_load, pull, 1.0 - exp(-delta / _LOAD_SECONDS))
	var pace: float = absf(speed)
	_motor.hold(clampf(pace / 4.0, 0.0, 1.0) * lerpf(0.2, 0.75, _load), pace / EngineSynth.MOTOR_SPEED)
	# Bis etwa 25 km/h taktet der Umrichter hörbar.
	var ramp: float = smoothstep(0.05, 0.5, pace) * (1.0 - smoothstep(4.0, 7.5, pace))
	_inverter.hold(ramp * minf(1.0, _load * 2.5) * 0.24, 0.82 + 0.05 * pace)
	_fans.hold(0.3 + 0.15 * _load)
