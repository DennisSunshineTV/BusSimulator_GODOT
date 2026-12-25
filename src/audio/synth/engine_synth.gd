class_name EngineSynth
extends RefCounted
## Antriebsgeräusche: Dieselmotoren Zündung für Zündung, Elektromotoren aus Zahneingriff und
## Umrichter.
##
## Alle Schleifen eines Motors enthalten gleich viele Arbeitsspiele. Gleichzeitig gestartet und auf
## dieselbe Drehzahl gebracht, bleiben sie im Takt und lassen sich überblenden.

## Stadtbusmotor mit rund acht und Reisebusmotor mit rund zwölf Litern Hubraum.
enum Size { CITY, COACH }

## Drehzahlen, für die es eigene Schleifen gibt.
const RPMS: PackedFloat32Array = [550.0, 850.0, 1200.0, 1600.0, 2100.0]
## Tempo in m/s, bei dem die Schleife des Elektromotors in Originalhöhe klingt.
const MOTOR_SPEED: float = 10.0

## Größere Motoren klingen tiefer.
const _SCALES: PackedFloat32Array = [1.0, 1.22]
const _CYCLES: int = 18
const _CYLINDERS: int = 6
## Zündfolge eines Reihensechszylinders; Zylinder 1 und 6 liegen am weitesten vom Auslass.
const _STRENGTHS: PackedFloat32Array = [1.0, 0.93, 1.04, 0.95, 1.05, 0.9]


## [param load_share] ist 1 unter Volllast und 0 im Schub.
static func diesel(rpm: float, load_share: float, which: Size) -> AudioStreamWAV:
	var size: float = _SCALES[which]
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = roundi(rpm * 10.0 + load_share * 3.0 + size * 100.0)
	var firing: float = 60.0 / rpm * 2.0 / _CYLINDERS
	var seconds: float = firing * _CYLINDERS * _CYCLES
	var pressure: PackedFloat32Array = Wave.silence(seconds)
	var knock: PackedFloat32Array = Wave.silence(seconds)
	var count: int = pressure.size()
	# Bei hoher Drehzahl überlagern sich die Auslassstöße, jeder einzelne ist kürzer.
	var width: float = minf(0.0019 * size, firing * 0.3)
	var pulse: PackedFloat32Array = _pulse(width)
	for shot: int in _CYLINDERS * _CYCLES:
		var strength: float = _STRENGTHS[shot % _CYLINDERS] * random.randf_range(0.93, 1.07)
		var at: float = shot * firing * float(count) / (seconds * Wave.RATE)
		Wave.mix(pressure, pulse, at, strength * lerpf(0.55, 1.0, load_share), true)
		_add_knock(knock, roundi(at * Wave.RATE), strength * lerpf(0.5, 1.0, load_share), random)
	Wave.filter(pressure, Biquad.high(45.0), true)
	# Auspuff und Motorblock.
	var body: PackedFloat32Array = Wave.resonate(pressure, [
		Vector3(62.0 / size, 1.8, 0.7), Vector3(118.0 / size, 2.4, 1.1), Vector3(215.0 / size, 2.6, 1.5),
		Vector3(385.0 / size, 3.0, 1.5), Vector3(690.0 / size, 3.0, 1.2),
	], 0.22, true)
	Wave.filter(body, Biquad.low(lerpf(1100.0, 1900.0, load_share)), true)
	var clatter: PackedFloat32Array = Wave.resonate(knock, [
		Vector3(820.0 / size, 5.0, 1.0), Vector3(1450.0 / size, 6.0, 0.9), Vector3(2300.0 / size, 6.0, 0.65),
		Vector3(3400.0 / size, 5.0, 0.4), Vector3(5200.0, 4.0, 0.16),
	], 0.0, true)
	var air: PackedFloat32Array = _breath(seconds, rpm, load_share, firing, random)
	var tone: PackedFloat32Array = _gears(count, rpm, load_share)
	body = Wave.levelled(body, 0.2, 10.0)
	# Im Leerlauf nagelt ein Diesel deutlich, im Schub ohne Einspritzung kaum.
	var idling: float = clampf((1100.0 - rpm) / 550.0, 0.0, 1.0)
	clatter = Wave.levelled(clatter, lerpf(lerpf(0.03, 0.062, idling), 0.075, load_share), 10.0)
	air = Wave.levelled(air, lerpf(0.016, 0.034, rpm / 2100.0) * lerpf(0.75, 1.3, load_share), 10.0)
	for index: int in count:
		body[index] += clatter[index] + air[index] + tone[index]
	return Wave.to_stream(Wave.levelled(Wave.saturate(body, 1.1), 0.2), true)


## Druckstoß eines Zylinders: steiler Anstieg, langer Ausklang, danach etwas Unterdruck.
static func _pulse(width: float) -> PackedFloat32Array:
	var data: PackedFloat32Array = Wave.silence(width * 6.0)
	for index: int in data.size():
		var time: float = float(index) / Wave.RATE / width
		data[index] = time * exp(1.0 - time) - 0.28 * maxf(time - 1.2, 0.0) * exp(1.9 - time)
	return data


## Nageln der Verbrennung: ein kurzer harter Schlag.
static func _add_knock(target: PackedFloat32Array, at: int, strength: float, random: RandomNumberGenerator) -> void:
	const LENGTH: int = 130
	for step: int in LENGTH:
		target[(at + step) % target.size()] += random.randf_range(-1.0, 1.0) * strength * exp(-step / 26.0)


## Ansaugen, Lüfter und Turbolader: Rauschen, das mit jeder Zündung leicht pulst.
static func _breath(
	seconds: float, rpm: float, load_share: float, firing: float, random: RandomNumberGenerator
) -> PackedFloat32Array:
	var data: PackedFloat32Array = Wave.pink(seconds, random)
	Wave.filter(data, Biquad.band(lerpf(480.0, 1250.0, rpm / 2100.0), 0.6), true)
	var turbo: PackedFloat32Array = Wave.noise(seconds, random)
	var pitch: float = lerpf(2600.0, 7800.0, clampf(rpm / 2100.0, 0.0, 1.0)) * lerpf(0.86, 1.08, load_share)
	Wave.filter(turbo, Biquad.band(pitch, 38.0), true)
	for index: int in data.size():
		var phase: float = float(index) / Wave.RATE / firing
		data[index] = data[index] * (0.8 + 0.2 * sin(TAU * phase)) + turbo[index] * 0.5 * (0.25 + load_share)
	return data


## Leises Singen der Steuerräder; ganze Schwingungszahl je Schleife.
static func _gears(count: int, rpm: float, load_share: float) -> PackedFloat32Array:
	const TEETH: PackedInt32Array = [19, 38, 57]
	var data: PackedFloat32Array = []
	data.resize(count)
	var turns: float = _CYCLES * 2.0
	for order: int in TEETH.size():
		var step: float = TAU * turns * TEETH[order] / count
		var gain: float = 0.0065 / (order + 1.0) * lerpf(0.6, 1.2, load_share) * clampf(rpm / 1200.0, 0.4, 1.2)
		for index: int in count:
			data[index] += sin(step * index + order) * gain
	return data


## Zahneingriff und Magnetfeld des Elektromotors bei [constant MOTOR_SPEED].
static func motor() -> AudioStreamWAV:
	const SECONDS: float = 2.0
	const PARTIALS: PackedVector2Array = [
		Vector2(310.0, 1.0), Vector2(620.0, 0.6), Vector2(930.0, 0.24), Vector2(1240.0, 0.32), Vector2(1860.0, 0.13),
		Vector2(2480.0, 0.09), Vector2(155.0, 0.35),
	]
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 11
	var data: PackedFloat32Array = Wave.silence(SECONDS)
	var count: int = data.size()
	for partial: Vector2 in PARTIALS:
		var step: float = TAU * partial.x * SECONDS / count
		var start: float = random.randf() * TAU
		# Rundlauffehler lassen jeden Ton im Takt der Welle leicht schweben.
		var sway: float = TAU * roundf(random.randf_range(9.0, 21.0)) / count
		for index: int in count:
			var turn: float = sin(sway * index)
			data[index] += sin(step * index + start + 0.25 * turn) * partial.y * (0.85 + 0.15 * turn)
	var rush: PackedFloat32Array = Wave.filter(Wave.pink(SECONDS, random), Biquad.band(900.0, 0.8), true)
	Wave.mix(data, Wave.levelled(rush, 0.12, 4.0), 0.0, 1.0)
	return Wave.to_stream(Wave.levelled(data, 0.16), true)


## Pfeifen des Umrichters beim Anfahren und Bremsen.
static func inverter() -> AudioStreamWAV:
	const SECONDS: float = 1.0
	const CARRIER: float = 1650.0
	const SIDE: float = 62.0
	var data: PackedFloat32Array = Wave.silence(SECONDS)
	for index: int in data.size():
		var time: float = float(index) / Wave.RATE
		data[index] = (
			sin(TAU * CARRIER * time) * 0.5
			+ sin(TAU * (CARRIER - SIDE * 2.0) * time) * 0.42 + sin(TAU * (CARRIER + SIDE * 2.0) * time) * 0.4
			+ sin(TAU * (CARRIER * 2.0 - SIDE) * time) * 0.2 + sin(TAU * (CARRIER * 2.0 + SIDE) * time) * 0.18
			+ sin(TAU * SIDE * 6.0 * time) * 0.3
		)
	return Wave.to_stream(Wave.levelled(data, 0.14), true)


## Lüfter, Pumpen und Umrichterkühlung des stehenden Elektrobusses.
static func auxiliaries() -> AudioStreamWAV:
	const SECONDS: float = 3.0
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 12
	var data: PackedFloat32Array = Wave.filter(Wave.pink(SECONDS, random), Biquad.band(420.0, 0.5), true)
	data = Wave.levelled(data, 0.1, 4.0)
	for hum: Vector2 in [
		Vector2(49.0, 0.03), Vector2(98.0, 0.045), Vector2(147.0, 0.02), Vector2(294.0, 0.012)
	] as Array[Vector2]:
		for index: int in data.size():
			data[index] += sin(TAU * hum.x * index / Wave.RATE) * hum.y
	return Wave.to_stream(Wave.levelled(data, 0.14), true)


## Dauerbremse: hydraulisches Rauschen mit tiefem Heulen.
static func retarder() -> AudioStreamWAV:
	const SECONDS: float = 2.0
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 13
	var data: PackedFloat32Array = Wave.noise(SECONDS, random)
	data = Wave.resonate(data, [
		Vector3(240.0, 14.0, 1.0), Vector3(480.0, 18.0, 0.9), Vector3(720.0, 18.0, 0.5), Vector3(1100.0, 3.0, 0.3)
	], 0.02, true)
	return Wave.to_stream(Wave.levelled(data, 0.16), true)
