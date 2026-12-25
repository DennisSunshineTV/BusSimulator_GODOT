class_name AirSynth
extends RefCounted
## Druckluft und Türen: Zischen der Ventile, Laufen der Flügel, Anschlagen und Verriegeln.


## Bremse gelöst: Die Luft der Zylinder entweicht kurz.
static func brake_release() -> AudioStreamWAV:
	return _once(_hiss(0.55, 0.012, 0.13, 2600.0, 31))


## Feststellbremse gesetzt: Die Federspeicher entlüften schlagartig und lange.
static func parking_set() -> AudioStreamWAV:
	var data: PackedFloat32Array = _hiss(1.5, 0.004, 0.36, 2100.0, 32)
	Wave.mix(data, _thump(95.0, 0.12, 33), 0.0, 0.5)
	return _once(data)


## Feststellbremse gelöst: Luft strömt ein, das Ventil klackt.
static func parking_released() -> AudioStreamWAV:
	var data: PackedFloat32Array = _hiss(0.7, 0.1, 0.16, 1500.0, 34)
	Wave.mix(data, _thump(180.0, 0.05, 35), 0.0, 0.6)
	return _once(data)


## Der Lufttrockner bläst ab.
static func purge() -> AudioStreamWAV:
	var data: PackedFloat32Array = _hiss(1.7, 0.002, 0.3, 3300.0, 36)
	Wave.mix(data, _thump(140.0, 0.07, 37), 0.0, 0.9)
	Wave.mix(data, _hiss(0.9, 0.05, 0.3, 1200.0, 38), 0.15, 0.35)
	return _once(data)


## Absenken und Anheben: gleichmäßiges Strömen als Schleife.
static func flow() -> AudioStreamWAV:
	const SECONDS: float = 2.0
	var data: PackedFloat32Array = Wave.noise(SECONDS, _random(39))
	data = Wave.resonate(data, [Vector3(1900.0, 1.2, 1.0), Vector3(4200.0, 1.6, 0.6), Vector3(420.0, 2.0, 0.4)], 0.03, true)
	return Wave.to_stream(Wave.levelled(data, 0.13), true)


## Schwenktür: Ventil, laufende Drehsäulen, Anschlag am Ende.
static func swing_door(is_opening: bool) -> AudioStreamWAV:
	const SECONDS: float = 2.3
	const RUN: float = 1.95
	var data: PackedFloat32Array = Wave.silence(SECONDS)
	Wave.mix(data, _hiss(0.8, 0.006, 0.17, 2300.0, 40), 0.0, 0.7)
	Wave.mix(data, _thump(210.0, 0.035, 41), 0.0, 0.5)
	Wave.mix(data, _mechanism(RUN, 190.0 if is_opening else 160.0, 42), 0.04, 0.32)
	if is_opening:
		Wave.mix(data, _thump(120.0, 0.07, 43), RUN - 0.05, 0.7)
		Wave.mix(data, _hiss(0.35, 0.01, 0.08, 2800.0, 44), RUN, 0.35)
	else:
		Wave.mix(data, _rubber(45), RUN - 0.06, 1.0)
		Wave.mix(data, _hiss(0.3, 0.01, 0.06, 2000.0, 46), RUN + 0.02, 0.3)
	return _once(data)


## Außenschiebetür: Entriegeln, Ausfahren, langes Gleiten, Verriegeln.
static func plug_door(is_opening: bool) -> AudioStreamWAV:
	const SECONDS: float = 3.6
	const RUN: float = 3.15
	var data: PackedFloat32Array = Wave.silence(SECONDS)
	Wave.mix(data, _thump(260.0, 0.03, 47), 0.0, 0.7)
	Wave.mix(data, _hiss(0.7, 0.01, 0.15, 2000.0, 48), 0.02, 0.45)
	Wave.mix(data, _mechanism(RUN, 240.0 if is_opening else 215.0, 49), 0.12, 0.34)
	Wave.mix(data, _thump(110.0, 0.09, 50), RUN - 0.1, 0.75)
	if not is_opening:
		Wave.mix(data, _rubber(51), RUN - 0.12, 0.8)
		Wave.mix(data, _thump(320.0, 0.025, 52), RUN + 0.12, 0.6)
	return _once(data)


static func _random(number: int) -> RandomNumberGenerator:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = number
	return random


static func _once(data: PackedFloat32Array) -> AudioStreamWAV:
	return Wave.to_stream(Wave.peaked(data), false)


## Ausströmende Luft. Mit dem Druck fällt auch die Tonhöhe.
static func _hiss(seconds: float, attack: float, fall: float, pitch: float, number: int) -> PackedFloat32Array:
	var bright: PackedFloat32Array = Wave.noise(seconds, _random(number))
	var dull: PackedFloat32Array = Wave.filter(bright.duplicate(), Biquad.band(pitch * 0.45, 0.7))
	bright = Wave.resonate(bright, [Vector3(pitch, 0.9, 1.0), Vector3(pitch * 2.3, 1.1, 0.8)], 0.08)
	Wave.multiply(bright, Wave.decay(seconds, attack, fall))
	Wave.multiply(dull, Wave.decay(seconds, attack * 2.0, fall * 1.7))
	Wave.mix(bright, dull, 0.0, 0.8)
	return Wave.peaked(bright, 1.0)


## Dumpfer Anschlag mit etwas Eigenklang.
static func _thump(pitch: float, fall: float, number: int) -> PackedFloat32Array:
	var seconds: float = fall * 6.0
	var data: PackedFloat32Array = Wave.noise(seconds, _random(number))
	Wave.multiply(data, Wave.decay(seconds, 0.0005, fall * 0.16))
	data = Wave.resonate(data, [
		Vector3(pitch, 3.0, 1.6), Vector3(pitch * 2.7, 5.0, 0.7), Vector3(pitch * 6.1, 7.0, 0.35)
	], 0.05)
	Wave.multiply(data, Wave.decay(seconds, 0.0005, fall))
	return Wave.peaked(data, 1.0)


## Gummilippen, die aufeinandertreffen.
static func _rubber(number: int) -> PackedFloat32Array:
	var data: PackedFloat32Array = _thump(82.0, 0.075, number)
	var slap: PackedFloat32Array = Wave.filter(Wave.noise(0.14, _random(number + 500)), Biquad.band(780.0, 0.9))
	Wave.multiply(slap, Wave.decay(0.14, 0.002, 0.022))
	Wave.mix(data, Wave.peaked(slap, 1.0), 0.0, 0.4)
	return data


## Laufender Türantrieb mit Rollen und Gestänge.
static func _mechanism(seconds: float, pitch: float, number: int) -> PackedFloat32Array:
	var random: RandomNumberGenerator = _random(number)
	var data: PackedFloat32Array = Wave.resonate(Wave.pink(seconds, random), [
		Vector3(pitch * 2.0, 2.0, 1.0), Vector3(1350.0, 2.0, 0.45), Vector3(2900.0, 2.5, 0.2)
	], 0.0)
	data = Wave.levelled(data, 0.2, 4.0)
	var phase: float = 0.0
	for index: int in data.size():
		var share: float = float(index) / data.size()
		# Der Antrieb läuft an und bremst vor dem Anschlag ab.
		var speed: float = smoothstep(0.0, 0.15, share) * (1.0 - 0.55 * smoothstep(0.75, 1.0, share))
		phase += TAU * pitch * (0.55 + 0.45 * speed) / Wave.RATE
		data[index] = (data[index] + (sin(phase) + 0.45 * sin(phase * 2.0) + 0.3 * sin(phase * 3.0)) * 0.12) * speed
	return Wave.peaked(data, 1.0)
