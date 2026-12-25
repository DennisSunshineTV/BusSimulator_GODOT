class_name EngineVoice
extends Node3D
## Klang des Dieselmotors: überblendet Schleifen nach Drehzahl und Last.
##
## Alle Schleifen laufen immer mit. Nur so bleiben ihre Zündungen im gleichen Takt.

const _LOAD_SECONDS: float = 0.14
const _REACH: float = 9.0

var _loaded: Array[SoundSource] = []
var _coasting: Array[SoundSource] = []
var _load: float = 0.0


static func create(size: EngineSynth.Size) -> EngineVoice:
	var voice: EngineVoice = EngineVoice.new()
	voice.name = "EngineVoice"
	for step: int in EngineSynth.RPMS.size():
		voice._loaded.append(voice._add(SoundLibrary.diesel(size, step, true)))
		voice._coasting.append(voice._add(SoundLibrary.diesel(size, step, false)))
	return voice


func _add(id: StringName) -> SoundSource:
	return SoundSource.create(self, Vector3.ZERO, id, SoundMixer.VEHICLE_OUTSIDE, _REACH)


func _ready() -> void:
	for source: SoundSource in _loaded + _coasting:
		source.volume_db = -80.0
		source.play()


func update(rpm: float, load_share: float, delta: float) -> void:
	_load = lerpf(_load, clampf(load_share, 0.0, 1.0), 1.0 - exp(-delta / _LOAD_SECONDS))
	var level: float = lerpf(0.34, 0.8, clampf(rpm / 2100.0, 0.0, 1.0)) * lerpf(0.72, 1.0, _load)
	var last: int = EngineSynth.RPMS.size() - 1
	for step: int in last + 1:
		var own: float = EngineSynth.RPMS[step]
		var share: float = 1.0
		if rpm < own and step > 0:
			share = clampf(inverse_lerp(EngineSynth.RPMS[step - 1], own, rpm), 0.0, 1.0)
		elif rpm > own and step < last:
			share = clampf(inverse_lerp(EngineSynth.RPMS[step + 1], own, rpm), 0.0, 1.0)
		_tune(_loaded[step], level * share * sqrt(_load), rpm / own)
		_tune(_coasting[step], level * share * sqrt(1.0 - _load), rpm / own)


static func _tune(source: SoundSource, level: float, pitch: float) -> void:
	source.volume_db = linear_to_db(maxf(level, 0.0001))
	source.pitch_scale = pitch
