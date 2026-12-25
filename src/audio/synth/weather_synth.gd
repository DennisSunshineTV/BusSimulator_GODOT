class_name WeatherSynth
extends RefCounted
## Regen, Wind, Donner, Laub und fließendes Wasser. Flächige Geräusche sind zweikanalig.


## Regen auf Straße, Wiese und Laub.
static func rain(is_heavy: bool) -> AudioStreamWAV:
	return Wave.to_stream(_rain(is_heavy, 81), true, _rain(is_heavy, 82))


static func _rain(is_heavy: bool, number: int) -> PackedFloat32Array:
	const SECONDS: float = 5.0
	var random: RandomNumberGenerator = _random(number)
	var data: PackedFloat32Array = Wave.noise(SECONDS, random)
	data = Wave.resonate(data, [
		Vector3(1100.0, 0.5, 0.45 if is_heavy else 0.2), Vector3(5200.0, 0.5, 1.0), Vector3(320.0, 0.7, 0.4 if is_heavy else 0.05)
	], 0.05, true)
	data = Wave.levelled(data, 0.1, 10.0)
	for _drop: int in 2600 if is_heavy else 1100:
		_drip(data, random.randi() % data.size(), random.randf_range(1400.0, 6800.0), 0.28 * random.randf() ** 4.0)
	return Wave.levelled(data, 0.13)


## Tropfen auf Dachblech und Scheibe, wie man sie im Wagen hört.
static func roof(is_heavy: bool) -> AudioStreamWAV:
	return Wave.to_stream(_roof(is_heavy, 83), true, _roof(is_heavy, 84))


static func _roof(is_heavy: bool, number: int) -> PackedFloat32Array:
	const SECONDS: float = 5.0
	var random: RandomNumberGenerator = _random(number)
	var hits: PackedFloat32Array = Wave.silence(SECONDS)
	for _drop: int in 5200 if is_heavy else 1300:
		var at: int = random.randi() % hits.size()
		var strength: float = 0.08 + random.randf() ** 5.0
		for step: int in 70:
			hits[(at + step) % hits.size()] += random.randf_range(-1.0, 1.0) * strength * exp(-step / 14.0)
	hits = Wave.resonate(hits, [
		Vector3(310.0, 2.2, 1.0), Vector3(780.0, 2.6, 0.8), Vector3(1650.0, 2.4, 0.5), Vector3(3400.0, 1.6, 0.3)
	], 0.05, true)
	return Wave.levelled(hits, 0.13)


static func _drip(target: PackedFloat32Array, at: int, pitch: float, strength: float) -> void:
	const LENGTH: int = 240
	for step: int in LENGTH:
		var turn: float = TAU * pitch * step / Wave.RATE * (1.0 + step * 0.0007)
		target[(at + step) % target.size()] += sin(turn) * strength * exp(-step / 55.0)


## Wind in der offenen Landschaft.
static func wind() -> AudioStreamWAV:
	return Wave.to_stream(_gusts(9.0, 260.0, 85), true, _gusts(9.0, 260.0, 86))


## Rauschende Blätter.
static func leaves() -> AudioStreamWAV:
	return Wave.to_stream(_gusts(8.0, 3600.0, 87), true, _gusts(8.0, 3600.0, 88))


static func _gusts(seconds: float, pitch: float, number: int) -> PackedFloat32Array:
	var random: RandomNumberGenerator = _random(number)
	var data: PackedFloat32Array = Wave.resonate(Wave.pink(seconds, random), [
		Vector3(pitch, 0.7, 1.0), Vector3(pitch * 2.2, 1.0, 0.4)
	], 0.02, true)
	# Beide Kanäle atmen gemeinsam, nur leicht versetzt.
	var lag: float = 0.35 if number % 2 == 0 else 0.0
	for index: int in data.size():
		var turn: float = TAU * index / data.size()
		data[index] *= 1.0 + 0.32 * sin(turn * 2.0 + lag) + 0.2 * sin(turn * 3.0 + 1.3 + lag) + 0.13 * sin(turn * 7.0 + 0.4)
	return Wave.levelled(data, 0.13)


## Ferner Donner: ein Schlag, der zwischen den Wolken nachrollt.
static func thunder(number: int) -> AudioStreamWAV:
	const SECONDS: float = 7.0
	var random: RandomNumberGenerator = _random(90 + number)
	var data: PackedFloat32Array = Wave.filter(Wave.pink(SECONDS, random), Biquad.low(240.0))
	Wave.filter(data, Biquad.high(42.0))
	var rolls: PackedFloat32Array = Wave.silence(SECONDS)
	for roll: int in random.randi_range(5, 8):
		var begin: float = 0.05 + roll * random.randf_range(0.35, 0.8)
		var swell: PackedFloat32Array = Wave.decay(minf(3.0, SECONDS - begin), random.randf_range(0.03, 0.3), 0.7)
		Wave.mix(rolls, swell, begin, random.randf_range(0.4, 1.0) * exp(-roll * 0.18))
	Wave.multiply(data, rolls)
	return Wave.to_stream(Wave.peaked(data), false)


## Plätschern eines kleinen Bachs: viele Blasen, deren Ton beim Platzen steigt.
static func brook() -> AudioStreamWAV:
	const SECONDS: float = 6.0
	var random: RandomNumberGenerator = _random(95)
	var data: PackedFloat32Array = Wave.filter(Wave.pink(SECONDS, random), Biquad.band(900.0, 0.4), true)
	data = Wave.levelled(data, 0.05, 10.0)
	for _bubble: int in 1500:
		var at: int = random.randi() % data.size()
		var pitch: float = random.randf_range(380.0, 1900.0)
		var length: int = roundi(random.randf_range(0.012, 0.05) * Wave.RATE)
		var strength: float = 0.16 * random.randf() ** 2.0
		var phase: float = 0.0
		for step: int in length:
			var share: float = float(step) / length
			phase += TAU * pitch * (1.0 + 0.5 * share) / Wave.RATE
			data[(at + step) % data.size()] += sin(phase) * strength * sin(PI * share) * (1.0 - share)
	return Wave.to_stream(Wave.levelled(data, 0.13), true)


## Fernes Rauschen einer Autobahn mit einzelnen Fahrzeugen darin.
static func motorway() -> AudioStreamWAV:
	return Wave.to_stream(_motorway(96), true, _motorway(97))


static func _motorway(number: int) -> PackedFloat32Array:
	const SECONDS: float = 14.0
	var random: RandomNumberGenerator = _random(number)
	var data: PackedFloat32Array = Wave.resonate(Wave.pink(SECONDS, random), [
		Vector3(110.0, 0.9, 0.8), Vector3(720.0, 0.8, 1.0)
	], 0.02, true)
	Wave.filter(data, Biquad.low(1500.0), true)
	var passing: PackedFloat32Array = Wave.silence(SECONDS)
	for index: int in passing.size():
		passing[index] = 0.55
	for _car: int in 11:
		var length: float = random.randf_range(1.6, 3.6)
		var swell: PackedFloat32Array = Wave.envelope(length, [
			Vector2(0.0, 0.0), Vector2(length * 0.5, random.randf_range(0.2, 0.7)), Vector2(length, 0.0)
		])
		Wave.mix(passing, swell, random.randf() * SECONDS, 1.0, true)
	return Wave.levelled(Wave.multiply(data, passing), 0.12)


static func _random(number: int) -> RandomNumberGenerator:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = number
	return random
