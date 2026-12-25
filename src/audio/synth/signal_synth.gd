class_name SignalSynth
extends RefCounted
## Signale und Bedienteile: Gong, Haltewunsch, Warntöne, Hupe, Relais, Schalter und Wischer.


## Dreiklang vor jeder Ansage.
static func gong() -> AudioStreamWAV:
	var data: PackedFloat32Array = Wave.silence(2.3)
	_strike(data, 0.0, 659.3, 0.55, 1.0)
	_strike(data, 0.34, 523.3, 0.6, 0.95)
	_strike(data, 0.68, 392.0, 0.75, 1.0)
	return _once(data, 0.7)


static func stop_request() -> AudioStreamWAV:
	var data: PackedFloat32Array = Wave.silence(1.3)
	_strike(data, 0.0, 988.0, 0.32, 1.0)
	_strike(data, 0.16, 784.0, 0.36, 0.9)
	return _once(data, 0.7)


## Piepen, während die Türen schließen.
static func door_warning() -> AudioStreamWAV:
	return _once(_beeps(3, 0.13, 0.3, 1750.0), 0.55)


## Rückfahrwarner; eine Schleife aus Ton und Pause.
static func reverse_warning() -> AudioStreamWAV:
	return Wave.to_stream(Wave.peaked(_beeps(1, 0.48, 1.0, 1230.0), 0.6), true)


## Fahrscheindrucker und Entwerter.
static func ticket() -> AudioStreamWAV:
	var data: PackedFloat32Array = Wave.silence(0.75)
	Wave.mix(data, _beeps(1, 0.09, 0.12, 2350.0), 0.0, 0.5)
	var random: RandomNumberGenerator = _random(61)
	var printer: PackedFloat32Array = Wave.filter(Wave.noise(0.5, random), Biquad.band(2700.0, 1.4))
	for index: int in printer.size():
		var time: float = float(index) / Wave.RATE
		printer[index] *= (0.35 + 0.65 * absf(sin(TAU * 58.0 * time))) * smoothstep(0.0, 0.02, time) * smoothstep(0.5, 0.46, time)
	Wave.mix(data, Wave.peaked(printer, 1.0), 0.2, 0.45)
	return _once(data, 0.6)


## Zweiklanghorn als Schleife.
static func horn() -> AudioStreamWAV:
	const SECONDS: float = 1.0
	var data: PackedFloat32Array = Wave.silence(SECONDS)
	for pitch: float in [370.0, 466.0] as Array[float]:
		for partial: int in range(1, 15):
			var gain: float = 1.0 / pow(partial, 0.75) * (1.35 if partial in [3, 4, 5] else 1.0)
			var step: float = TAU * pitch * partial / Wave.RATE
			for index: int in data.size():
				data[index] += sin(step * index + partial * 1.7) * gain
	Wave.filter(data, Biquad.low(5200.0), true)
	return Wave.to_stream(Wave.levelled(Wave.saturate(Wave.peaked(data, 1.0), 1.4), 0.3), true)


## Blinkrelais: heller Schlag beim Anziehen, dunkler beim Abfallen.
static func relay(is_closing: bool) -> AudioStreamWAV:
	return _once(_tap(1500.0 if is_closing else 1080.0, 0.011, 62 if is_closing else 63), 0.8)


static func switch_click() -> AudioStreamWAV:
	var data: PackedFloat32Array = Wave.silence(0.12)
	Wave.mix(data, _tap(2100.0, 0.007, 64), 0.0, 0.7)
	Wave.mix(data, _tap(950.0, 0.012, 65), 0.028, 1.0)
	return _once(data, 0.8)


## Ein Hub des Scheibenwischers; [param is_dry] rubbelt und quietscht.
static func wiper(is_dry: bool) -> AudioStreamWAV:
	const SECONDS: float = 0.95
	var random: RandomNumberGenerator = _random(66 if is_dry else 67)
	var sweep: PackedFloat32Array = Wave.filter(Wave.noise(SECONDS, random), Biquad.band(2300.0 if is_dry else 1500.0, 0.7))
	var phase: float = 0.0
	for index: int in sweep.size():
		var time: float = float(index) / Wave.RATE
		var pace: float = sin(PI * time / SECONDS)
		phase += TAU * (34.0 + 40.0 * pace) / Wave.RATE
		var flutter: float = 1.0 if not is_dry else 0.45 + 0.55 * maxf(sin(phase), 0.0)
		var squeak: float = 0.0 if not is_dry else sin(phase * 17.0) * 0.05 * smoothstep(0.55, 0.9, pace)
		sweep[index] = (sweep[index] * flutter + squeak) * pow(pace, 0.6)
	sweep = Wave.peaked(sweep, 0.8)
	for index: int in sweep.size():
		var time: float = float(index) / Wave.RATE
		sweep[index] += (sin(TAU * 96.0 * time) + 0.5 * sin(TAU * 192.0 * time) + 0.3 * sin(TAU * 768.0 * time)) * (
			0.02 * sin(PI * time / SECONDS)
		)
	Wave.mix(sweep, _tap(420.0, 0.02, 68), SECONDS - 0.12, 0.35)
	return _once(sweep, 0.8)


## Bremsbelag kurz vor dem Stillstand: leises Singen mit Reibung.
static func brake_squeal() -> AudioStreamWAV:
	const SECONDS: float = 1.5
	var random: RandomNumberGenerator = _random(69)
	var data: PackedFloat32Array = Wave.resonate(Wave.noise(SECONDS, random), [
		Vector3(410.0, 9.0, 0.7), Vector3(1840.0, 60.0, 1.6), Vector3(3680.0, 60.0, 0.6), Vector3(900.0, 1.0, 0.25)
	], 0.0, true)
	return Wave.to_stream(Wave.levelled(data, 0.14), true)


static func press() -> AudioStreamWAV:
	var data: PackedFloat32Array = Wave.silence(0.16)
	Wave.mix(data, _tap(620.0, 0.014, 70), 0.0, 1.0)
	_strike(data, 0.002, 520.0, 0.03, 0.35)
	return _once(data, 0.6)


static func hover() -> AudioStreamWAV:
	return _once(_tap(1350.0, 0.006, 71), 0.4)


static func _random(number: int) -> RandomNumberGenerator:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = number
	return random


static func _once(data: PackedFloat32Array, highest: float) -> AudioStreamWAV:
	return Wave.to_stream(Wave.peaked(data, highest), false)


## Angeschlagener Klangstab.
static func _strike(target: PackedFloat32Array, at: float, pitch: float, fall: float, gain: float) -> void:
	const PARTIALS: PackedVector3Array = [
		Vector3(1.0, 1.0, 1.0), Vector3(2.0, 0.24, 0.6), Vector3(3.01, 0.11, 0.35), Vector3(5.4, 0.05, 0.14)
	]
	var start: int = roundi(at * Wave.RATE)
	var count: int = target.size() - start
	for partial: Vector3 in PARTIALS:
		var step: float = TAU * pitch * partial.x / Wave.RATE
		var factor: float = exp(-1.0 / (fall * partial.z * Wave.RATE))
		var level: float = gain * partial.y
		for index: int in count:
			level *= factor
			var edge: float = minf(1.0, index / 130.0) * minf(1.0, (count - index) / 2000.0)
			target[start + index] += sin(step * index) * level * edge


static func _beeps(number: int, length: float, pitch_seconds: float, pitch: float) -> PackedFloat32Array:
	var data: PackedFloat32Array = Wave.silence(number * pitch_seconds)
	for index: int in data.size():
		var time: float = fmod(float(index) / Wave.RATE, pitch_seconds)
		if time > length:
			continue
		var level: float = minf(1.0, time / 0.004) * minf(1.0, (length - time) / 0.006)
		data[index] = (sin(TAU * pitch * time) + 0.28 * sin(TAU * pitch * 3.0 * time)) * level
	return data


## Kleiner trockener Schlag von Kunststoff oder Metall.
static func _tap(pitch: float, fall: float, number: int) -> PackedFloat32Array:
	var seconds: float = maxf(fall * 7.0, 0.04)
	var data: PackedFloat32Array = Wave.noise(seconds, _random(number))
	Wave.multiply(data, Wave.decay(seconds, 0.0002, fall * 0.25))
	data = Wave.resonate(data, [
		Vector3(pitch, 5.0, 1.0), Vector3(pitch * 2.4, 7.0, 0.6), Vector3(pitch * 0.31, 2.0, 0.6)
	], 0.12)
	Wave.multiply(data, Wave.decay(seconds, 0.0002, fall))
	return Wave.peaked(data, 1.0)
