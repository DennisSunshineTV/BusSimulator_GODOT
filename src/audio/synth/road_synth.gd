class_name RoadSynth
extends RefCounted
## Rollen, Fahrtwind und Stöße der Fahrbahn.


## Reifen auf trockenem Asphalt.
static func dry() -> AudioStreamWAV:
	const SECONDS: float = 4.0
	var data: PackedFloat32Array = Wave.pink(SECONDS, _random(21))
	data = Wave.resonate(data, [
		Vector3(75.0, 1.6, 1.6), Vector3(230.0, 1.4, 0.7), Vector3(850.0, 1.1, 1.0), Vector3(1700.0, 1.4, 0.35)
	], 0.12, true)
	Wave.filter(data, Biquad.low(3200.0), true)
	return Wave.to_stream(Wave.levelled(data, 0.18), true)


## Wasser, das die Reifen verdrängen und gegen die Radkästen werfen.
static func wet() -> AudioStreamWAV:
	const SECONDS: float = 4.0
	var random: RandomNumberGenerator = _random(22)
	var data: PackedFloat32Array = Wave.filter(Wave.noise(SECONDS, random), Biquad.high(1100.0), true)
	Wave.filter(data, Biquad.low(7500.0), true)
	_sway(data, random, 0.22)
	var patter: PackedFloat32Array = Wave.silence(SECONDS)
	for _drop: int in 900:
		_click(patter, random.randi() % patter.size(), 60, random.randf_range(0.2, 1.0), random)
	patter = Wave.resonate(patter, [Vector3(700.0, 3.0, 1.0), Vector3(1900.0, 3.0, 0.7)], 0.1, true)
	Wave.mix(data, Wave.levelled(patter, Wave.power(data) * 0.5, 10.0), 0.0, 1.0)
	return Wave.to_stream(Wave.levelled(data, 0.16), true)


## Schotter und Feldweg: knirschende Steine über dumpfem Rollen.
static func gravel() -> AudioStreamWAV:
	const SECONDS: float = 4.0
	var random: RandomNumberGenerator = _random(23)
	var stones: PackedFloat32Array = Wave.silence(SECONDS)
	for _stone: int in 2600:
		_click(stones, random.randi() % stones.size(), random.randi_range(25, 160), random.randf() ** 3.0, random)
	stones = Wave.resonate(stones, [
		Vector3(620.0, 2.0, 0.8), Vector3(1500.0, 2.2, 1.0), Vector3(3100.0, 2.0, 0.6)
	], 0.12, true)
	var rumble: PackedFloat32Array = Wave.filter(Wave.pink(SECONDS, random), Biquad.low(170.0), true)
	_sway(rumble, random, 0.4)
	Wave.mix(stones, Wave.levelled(rumble, Wave.power(stones) * 1.3, 10.0), 0.0, 1.0)
	return Wave.to_stream(Wave.levelled(stones, 0.17), true)


## Knarzender Schnee unter den Reifen.
static func snow() -> AudioStreamWAV:
	const SECONDS: float = 4.0
	var random: RandomNumberGenerator = _random(24)
	var data: PackedFloat32Array = Wave.silence(SECONDS)
	for _grain: int in 1500:
		_click(data, random.randi() % data.size(), random.randi_range(120, 420), random.randf() ** 2.0, random)
	Wave.filter(data, Biquad.band(950.0, 0.7), true)
	Wave.filter(data, Biquad.low(2400.0), true)
	return Wave.to_stream(Wave.levelled(data, 0.15), true)


## Fahrtwind an Dach, Spiegeln und Scheibe.
static func wind() -> AudioStreamWAV:
	const SECONDS: float = 5.0
	var random: RandomNumberGenerator = _random(25)
	var data: PackedFloat32Array = Wave.pink(SECONDS, random)
	data = Wave.resonate(data, [
		Vector3(180.0, 0.8, 1.0), Vector3(520.0, 1.0, 0.7), Vector3(1250.0, 4.0, 0.3)
	], 0.05, true)
	_sway(data, random, 0.25)
	return Wave.to_stream(Wave.levelled(data, 0.17), true)


## Klappern von Haltestangen, Klappen und Scheiben im Wagen.
static func rattle() -> AudioStreamWAV:
	const SECONDS: float = 3.0
	var random: RandomNumberGenerator = _random(26)
	var data: PackedFloat32Array = Wave.silence(SECONDS)
	var at: float = 0.0
	while at < SECONDS - 0.12:
		for _tap: int in random.randi_range(2, 6):
			_click(data, roundi(at * Wave.RATE), random.randi_range(20, 70), random.randf_range(0.25, 1.0), random)
			at += random.randf_range(0.011, 0.03)
		at += random.randf_range(0.015, 0.14)
	data = Wave.resonate(data, [
		Vector3(240.0, 5.0, 0.9), Vector3(690.0, 9.0, 0.8), Vector3(1420.0, 12.0, 0.7), Vector3(2650.0, 14.0, 0.4)
	], 0.03, true)
	return Wave.to_stream(Wave.levelled(data, 0.13), true)


## Schlag durch Federung und Aufbau, wenn ein Rad über eine Kante rollt.
static func bump() -> AudioStreamWAV:
	const SECONDS: float = 0.55
	var random: RandomNumberGenerator = _random(27)
	var data: PackedFloat32Array = Wave.silence(SECONDS)
	_click(data, 60, 700, 1.0, random)
	_click(data, 2100, 500, 0.45, random)
	data = Wave.resonate(data, [
		Vector3(48.0, 2.5, 2.4), Vector3(95.0, 3.0, 1.5), Vector3(210.0, 3.5, 0.7), Vector3(620.0, 5.0, 0.22)
	], 0.03)
	Wave.multiply(data, Wave.decay(SECONDS, 0.001, 0.12))
	return Wave.to_stream(Wave.peaked(data), false)


## Aufprall auf ein Hindernis: Blech, Kunststoff und Glas.
static func crash() -> AudioStreamWAV:
	const SECONDS: float = 1.5
	var random: RandomNumberGenerator = _random(28)
	var data: PackedFloat32Array = Wave.silence(SECONDS)
	_click(data, 40, 2600, 1.0, random)
	for _piece: int in 34:
		var late: float = random.randf() ** 2.0
		_click(data, roundi((0.02 + late * 0.8) * Wave.RATE), random.randi_range(60, 500), 0.4 * (1.0 - late), random)
	data = Wave.resonate(data, [
		Vector3(62.0, 2.0, 2.2), Vector3(170.0, 3.0, 1.3), Vector3(430.0, 8.0, 0.8), Vector3(980.0, 12.0, 0.6),
		Vector3(2150.0, 14.0, 0.4), Vector3(4700.0, 10.0, 0.25)
	], 0.12)
	Wave.multiply(data, Wave.decay(SECONDS, 0.001, 0.32))
	return Wave.to_stream(Wave.peaked(Wave.saturate(data, 1.6)), false)


static func _random(number: int) -> RandomNumberGenerator:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = number
	return random


## Kurzer Schlag aus Rauschen, der in [param length] Abtastwerten verklingt.
static func _click(
	target: PackedFloat32Array, at: int, length: int, strength: float, random: RandomNumberGenerator
) -> void:
	var fall: float = length * 0.22
	for step: int in length:
		target[(at + step) % target.size()] += random.randf_range(-1.0, 1.0) * strength * exp(-step / fall)


## Langsames Auf und Ab der Lautstärke, das in die Schleife passt.
static func _sway(data: PackedFloat32Array, random: RandomNumberGenerator, depth: float) -> void:
	var starts: PackedFloat32Array = [random.randf() * TAU, random.randf() * TAU, random.randf() * TAU]
	for index: int in data.size():
		var turn: float = TAU * index / data.size()
		data[index] *= 1.0 + depth * (
			0.5 * sin(turn * 2.0 + starts[0]) + 0.3 * sin(turn * 5.0 + starts[1]) + 0.2 * sin(turn * 11.0 + starts[2])
		)
