class_name NatureSynth
extends RefCounted
## Stimmen der Tiere und Kirchenglocken. Jede Vogelart singt nach dem Muster ihres Vorbilds.


## Amsel: flötende, getragene Töne mit leisem Schnörkel am Ende.
static func blackbird(number: int) -> AudioStreamWAV:
	var random: RandomNumberGenerator = _random(100 + number)
	var data: PackedFloat32Array = Wave.silence(2.8)
	var at: float = 0.03
	var pitch: float = random.randf_range(1900.0, 2300.0)
	for _note: int in random.randi_range(4, 6):
		var length: float = random.randf_range(0.12, 0.34)
		var next: float = clampf(pitch * random.randf_range(0.76, 1.32), 1600.0, 3000.0)
		_whistle(data, at, length, pitch, lerpf(pitch, next, 0.35), 0.9, random.randf_range(0.0, 0.02))
		at += length + random.randf_range(0.02, 0.09)
		pitch = next
	for _twitter: int in 5:
		_whistle(data, at, 0.035, random.randf_range(3800.0, 6500.0), random.randf_range(3500.0, 6500.0), 0.22, 0.0)
		at += 0.055
	return _once(data)


## Kohlmeise: „zi-da, zi-da, zi-da“.
static func great_tit(number: int) -> AudioStreamWAV:
	var random: RandomNumberGenerator = _random(110 + number)
	var data: PackedFloat32Array = Wave.silence(2.4)
	var high: float = random.randf_range(5600.0, 6300.0)
	var low: float = high * random.randf_range(0.68, 0.76)
	var pace: float = random.randf_range(0.36, 0.44)
	for turn: int in random.randi_range(4, 5):
		_whistle(data, 0.03 + turn * pace, 0.13, high, high * 0.98, 0.8, 0.0)
		_whistle(data, 0.03 + turn * pace + pace * 0.48, 0.15, low, low * 0.99, 1.0, 0.0)
	return _once(data)


## Buchfink: fallende, schneller werdende Reihe mit Überschlag.
static func chaffinch(number: int) -> AudioStreamWAV:
	var random: RandomNumberGenerator = _random(120 + number)
	var data: PackedFloat32Array = Wave.silence(2.6)
	var at: float = 0.03
	var pitch: float = random.randf_range(5200.0, 5700.0)
	for note: int in 11:
		_whistle(data, at, 0.075, pitch * 1.16, pitch * 0.82, 0.55 + note * 0.03, 0.0)
		at += lerpf(0.17, 0.095, note / 10.0)
		pitch *= 0.945
	_whistle(data, at, 0.1, 2700.0, 4900.0, 1.0, 0.0)
	_whistle(data, at + 0.12, 0.14, 4600.0, 2500.0, 0.95, 0.0)
	return _once(data)


## Haussperlinge: durcheinander tschilpend.
static func sparrow(number: int) -> AudioStreamWAV:
	var random: RandomNumberGenerator = _random(130 + number)
	var data: PackedFloat32Array = Wave.silence(2.6)
	var at: float = 0.02
	while at < 2.4:
		var pitch: float = random.randf_range(2700.0, 3900.0)
		var gain: float = random.randf_range(0.45, 1.0)
		_whistle(data, at, 0.05, pitch, pitch * 1.45, gain, 0.0, 0.45)
		_whistle(data, at + 0.05, 0.07, pitch * 1.4, pitch * 0.85, gain, 0.0, 0.45)
		at += random.randf_range(0.17, 0.42)
	return _once(data)


## Zilpzalp: ruft seinen Namen.
static func chiffchaff(number: int) -> AudioStreamWAV:
	var random: RandomNumberGenerator = _random(140 + number)
	var data: PackedFloat32Array = Wave.silence(3.2)
	for note: int in 9:
		var pitch: float = 4900.0 if random.randf() < 0.5 else 4150.0
		_whistle(data, 0.03 + note * 0.34, 0.11, pitch * 1.3, pitch * 0.86, 0.9, 0.0)
	return _once(data)


## Ringeltaube: „hu-HUU-hu, hu-hu“.
static func wood_pigeon() -> AudioStreamWAV:
	var data: PackedFloat32Array = Wave.silence(5.6)
	const CALLS: PackedVector3Array = [
		Vector3(0.0, 0.34, 0.7), Vector3(0.44, 0.62, 1.0), Vector3(1.14, 0.42, 0.85), Vector3(1.78, 0.26, 0.7),
		Vector3(2.1, 0.3, 0.65),
	]
	for verse: int in 2:
		for cry: Vector3 in CALLS:
			_whistle(data, 0.03 + verse * 2.75 + cry.x, cry.y, 455.0, 485.0, cry.z, 0.03, 0.18)
	var breath: PackedFloat32Array = Wave.filter(Wave.noise(5.6, _random(150)), Biquad.band(520.0, 5.0))
	for index: int in data.size():
		data[index] += breath[index] * absf(data[index]) * 0.9
	return _once(data)


## Rabenkrähe.
static func crow(number: int) -> AudioStreamWAV:
	var random: RandomNumberGenerator = _random(160 + number)
	var data: PackedFloat32Array = Wave.silence(2.6)
	for cry: int in random.randi_range(2, 4):
		var length: float = random.randf_range(0.3, 0.42)
		var caw: PackedFloat32Array = Wave.silence(length)
		var phase: float = 0.0
		for index: int in caw.size():
			var share: float = float(index) / caw.size()
			phase += (520.0 + 60.0 * sin(PI * share) + random.randf_range(-90.0, 90.0)) / Wave.RATE
			caw[index] = (fposmod(phase, 1.0) - 0.5) * sin(PI * pow(share, 0.6)) * (0.7 + 0.3 * sin(TAU * 78.0 * share * length))
		caw = Wave.resonate(caw, [Vector3(1150.0, 3.0, 1.0), Vector3(1750.0, 4.0, 0.9), Vector3(2900.0, 4.0, 0.35)], 0.06)
		Wave.mix(data, Wave.peaked(caw, 1.0), 0.02 + cry * 0.6, 0.9)
	return _once(data)


## Waldkauz: ein langer Ruf, dann ein bebender.
static func owl() -> AudioStreamWAV:
	var data: PackedFloat32Array = Wave.silence(5.4)
	_whistle(data, 0.05, 0.75, 800.0, 740.0, 0.85, 0.0, 0.1)
	_whistle(data, 2.9, 0.12, 760.0, 770.0, 0.4, 0.0, 0.1)
	var tremble: PackedFloat32Array = Wave.silence(1.7)
	_whistle(tremble, 0.0, 1.65, 860.0, 760.0, 1.0, 0.0, 0.1)
	for index: int in tremble.size():
		var time: float = float(index) / Wave.RATE
		tremble[index] *= lerpf(0.5 + 0.5 * sin(TAU * 13.0 * time), 1.0, smoothstep(0.7, 1.1, time))
	Wave.mix(data, tremble, 3.3, 1.0)
	return _once(data)


## Grillen einer Sommernacht.
static func crickets() -> AudioStreamWAV:
	return Wave.to_stream(_crickets(170), true, _crickets(171))


static func _crickets(number: int) -> PackedFloat32Array:
	const SECONDS: float = 6.0
	var random: RandomNumberGenerator = _random(number)
	var data: PackedFloat32Array = Wave.silence(SECONDS)
	for _animal: int in 7:
		var pitch: float = random.randf_range(4100.0, 4900.0)
		var chirps: int = random.randi_range(13, 19)
		var gain: float = random.randf_range(0.1, 1.0) ** 1.5
		var start: float = random.randf()
		for chirp: int in chirps:
			for pulse: int in 4:
				var at: float = (chirp + start) * SECONDS / chirps + pulse * 0.034
				_whistle(data, fposmod(at, SECONDS), 0.022, pitch, pitch * 1.01, gain, 0.0)
	return Wave.levelled(data, 0.07)


## Heuschrecken über der Wiese an heißen Tagen.
static func grasshoppers() -> AudioStreamWAV:
	return Wave.to_stream(_grasshoppers(172), true, _grasshoppers(173))


static func _grasshoppers(number: int) -> PackedFloat32Array:
	const SECONDS: float = 7.0
	var random: RandomNumberGenerator = _random(number)
	var rasp: PackedFloat32Array = Wave.filter(Wave.noise(SECONDS, random), Biquad.band(8200.0, 1.6), true)
	var level: PackedFloat32Array = Wave.silence(SECONDS)
	for _animal: int in 6:
		var length: float = random.randf_range(0.7, 1.9)
		var rate: float = random.randf_range(17.0, 26.0)
		var song: PackedFloat32Array = Wave.envelope(length, [Vector2(0.0, 0.1), Vector2(length * 0.7, 1.0), Vector2(length, 0.0)])
		for index: int in song.size():
			song[index] *= 0.35 + 0.65 * maxf(sin(TAU * rate * index / Wave.RATE), 0.0)
		Wave.mix(level, song, random.randf() * SECONDS, random.randf_range(0.15, 1.0), true)
	return Wave.levelled(Wave.multiply(rasp, level), 0.05)


## Kirchenglocke mit Unterton, Prime, Mollterz, Quinte und Oktave; die tiefen Töne klingen lange nach.
static func bell(pitch: float) -> AudioStreamWAV:
	const SECONDS: float = 7.0
	const PARTIALS: PackedVector3Array = [
		Vector3(0.5, 0.55, 3.4), Vector3(1.0, 0.5, 1.9), Vector3(1.19, 0.6, 1.6), Vector3(1.5, 0.22, 1.0),
		Vector3(2.0, 0.85, 1.05), Vector3(2.52, 0.24, 0.6), Vector3(2.66, 0.22, 0.55), Vector3(3.0, 0.3, 0.5),
		Vector3(4.16, 0.26, 0.32), Vector3(5.43, 0.17, 0.2), Vector3(6.8, 0.1, 0.12), Vector3(8.2, 0.07, 0.08),
	]
	var data: PackedFloat32Array = Wave.silence(SECONDS)
	for partial: Vector3 in PARTIALS:
		var step: float = TAU * pitch * partial.x / Wave.RATE
		var factor: float = exp(-1.0 / (partial.z * Wave.RATE))
		var level: float = partial.y
		# Keine Glocke ist ganz rund: Zwei fast gleiche Töne schweben gegeneinander.
		var beat: float = TAU * 0.55 * partial.x / Wave.RATE
		for index: int in data.size():
			level *= factor
			data[index] += sin(step * index) * (0.82 + 0.18 * cos(beat * index)) * level * minf(1.0, index / 60.0)
	for index: int in 9000:
		data[data.size() - 1 - index] *= index / 9000.0
	return _once(data)


static func _random(number: int) -> RandomNumberGenerator:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = number
	return random


static func _once(data: PackedFloat32Array) -> AudioStreamWAV:
	return Wave.to_stream(Wave.peaked(data, 0.8), false)


## Pfiff mit gleitender Tonhöhe. [param vibrato] ist der Anteil des Bebens, [param reed] der Oberton.
static func _whistle(
	target: PackedFloat32Array, at: float, length: float, from: float, to: float, gain: float,
	vibrato: float, reed: float = 0.06
) -> void:
	var start: int = roundi(at * Wave.RATE)
	var count: int = roundi(length * Wave.RATE)
	var phase: float = 0.0
	for step: int in count:
		var place: int = start + step
		if place >= target.size():
			return
		var share: float = float(step) / count
		var pitch: float = lerpf(from, to, smoothstep(0.0, 1.0, share)) * (1.0 + vibrato * sin(TAU * 22.0 * step / Wave.RATE))
		phase += TAU * pitch / Wave.RATE
		target[place] += (sin(phase) + reed * sin(phase * 2.0)) * gain * pow(sin(PI * share), 0.7)
