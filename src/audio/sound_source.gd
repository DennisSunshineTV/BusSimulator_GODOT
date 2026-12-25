class_name SoundSource
extends AudioStreamPlayer3D
## Klangquelle an einem festen Ort, etwa ein Rad oder eine Tür.

## Leisere Schleifen werden angehalten.
const _INAUDIBLE: float = 0.0015


## [param reach] ist die Entfernung in Metern, in der der Klang seine eigene Lautstärke hat; mit
## doppelter Entfernung wird er halb so laut.
static func create(
	parent: Node, at: Vector3, id: StringName, channel: StringName, reach: float
) -> SoundSource:
	var source: SoundSource = SoundSource.new()
	source.name = String(id).to_pascal_case()
	source.stream = SoundLibrary.stream(id)
	source.bus = channel
	source.unit_size = reach
	source.max_db = 0.0
	source.max_polyphony = 2
	source.panning_strength = 0.8
	# Innen ist es für Höhenverlust in der Luft zu nah.
	if channel != SoundMixer.VEHICLE_OUTSIDE and channel != SoundMixer.NATURE_OUTSIDE:
		source.attenuation_filter_cutoff_hz = 20500.0
	source.position = at
	parent.add_child(source, true)
	return source


## Führt eine Schleife mit [param level] (0 bis 1) und Tonhöhe weiter.
func hold(level: float, pitch: float = 1.0) -> void:
	if level < _INAUDIBLE:
		if playing:
			stop()
		return
	volume_db = linear_to_db(level)
	pitch_scale = maxf(pitch, 0.02)
	if not playing:
		play(randf() * stream.get_length())


## Spielt einen einzelnen Klang, bei Bedarf erst ab [param from] Sekunden.
func strike(level: float, pitch: float = 1.0, from: float = 0.0) -> void:
	volume_db = linear_to_db(maxf(level, 0.0001))
	pitch_scale = pitch
	play(from)
