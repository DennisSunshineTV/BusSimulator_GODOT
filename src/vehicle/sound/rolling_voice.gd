class_name RollingVoice
extends Node
## Räder eines Wagenteils: Rollen je nach Untergrund, Stöße und Klappern im Aufbau.

const _FULL_SPEED: float = 22.0
## Ab dieser Einfedergeschwindigkeit in m/s schlägt ein Stoß hörbar durch.
const _BUMP_SPEED: float = 0.2
const _BUMP_PAUSE: float = 0.16

var _section: BusSection
var _dry: SoundSource
var _wet: SoundSource
var _gravel: SoundSource
var _snow: SoundSource
var _bump: SoundSource
var _rattle: SoundSource
var _compressions: PackedFloat32Array = []
var _shaking: float = 0.0
var _since_bump: float = 1.0
var _paved: float = 1.0


static func create(section: BusSection) -> RollingVoice:
	var voice: RollingVoice = RollingVoice.new()
	voice.name = "RollingVoice"
	voice._section = section
	var station: float = section.segment.axles[-1].station
	var low: Vector3 = Vector3(0.0, 0.3, section.local_z(station))
	const OUTSIDE: StringName = SoundMixer.VEHICLE_OUTSIDE
	const INSIDE: StringName = SoundMixer.VEHICLE_INSIDE
	voice._dry = SoundSource.create(section, low, SoundLibrary.ROAD_DRY, OUTSIDE, 8.0)
	voice._wet = SoundSource.create(section, low, SoundLibrary.ROAD_WET, OUTSIDE, 8.0)
	voice._gravel = SoundSource.create(section, low, SoundLibrary.ROAD_GRAVEL, OUTSIDE, 8.0)
	voice._snow = SoundSource.create(section, low, SoundLibrary.ROAD_SNOW, OUTSIDE, 8.0)
	voice._bump = SoundSource.create(section, low, SoundLibrary.BUMP, OUTSIDE, 9.0)
	voice._rattle = SoundSource.create(section, Vector3(0.0, 1.6, 0.0), SoundLibrary.RATTLE, INSIDE, 5.0)
	voice._compressions.resize(section.wheels.size())
	return voice


## Merkt sich Stöße; läuft im Takt der Fahrphysik, damit keiner verloren geht.
func feel(delta: float) -> void:
	_since_bump += delta
	var hardest: float = 0.0
	for index: int in _section.wheels.size():
		var wheel: BusWheel = _section.wheels[index]
		var rate: float = absf(wheel.compression - _compressions[index]) / delta
		_compressions[index] = wheel.compression
		hardest = maxf(hardest, rate)
	_shaking = lerpf(_shaking, hardest, 1.0 - exp(-delta / 0.12))
	if hardest > _BUMP_SPEED and _since_bump > _BUMP_PAUSE and absf(_section.linear_velocity.length()) > 0.4:
		_since_bump = 0.0
		var level: float = clampf((hardest - _BUMP_SPEED) * 0.6, 0.04, 0.6)
		_bump.strike(level, randf_range(0.88, 1.15))


func update(delta: float) -> void:
	var pace: float = _section.linear_velocity.length()
	var turning: float = 0.0
	var paved: float = 0.0
	for wheel: BusWheel in _section.wheels:
		if wheel.is_grounded:
			turning += 1.0
			paved += 1.0 if wheel.is_on_road else 0.0
	_paved = lerpf(_paved, paved / maxf(turning, 1.0), 1.0 - exp(-delta / 0.1))
	turning /= maxf(_section.wheels.size(), 1.0)
	var share: float = pace / _FULL_SPEED
	var level: float = turning * pow(minf(share, 1.4), 1.35)
	var pitch: float = 0.72 + 0.4 * share
	var ground: GroundCondition = Atmosphere.ground
	var water: float = clampf(ground.wetness * 0.55 + ground.puddles * 0.45, 0.0, 1.0)
	_dry.hold(level * _paved * (1.0 - 0.45 * water) * (1.0 - 0.75 * ground.road_snow) * 0.75, pitch)
	_wet.hold(level * _paved * water * (1.0 - ground.road_snow) * 0.8, pitch)
	_snow.hold(minf(share * 2.5, 0.6) * turning * ground.road_snow, 0.8 + 0.5 * share)
	_gravel.hold(minf(share * 4.0, 1.0) * turning * (1.0 - _paved) * 0.9, 0.75 + 0.9 * share)
	_rattle.hold(clampf((_shaking - 0.03) * 2.2, 0.0, 0.8) * smoothstep(0.5, 4.0, pace), 0.96 + 0.1 * share)
