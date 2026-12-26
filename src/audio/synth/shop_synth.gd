class_name ShopSynth
extends RefCounted
## Geräusche in Geschäften: Schiebetür, Ladentür, Türglocke, Kühlung, Scannerkasse und Lüftung.


## Automatische Schiebetür: leiser Riemenantrieb mit Rollen, am Ende ein weicher Anschlag.
static func sliding_door(is_opening: bool) -> AudioStreamWAV:
	const SECONDS: float = 0.95
	var number: int = 811 if is_opening else 812
	var pitch: float = 172.0 if is_opening else 154.0
	var data: PackedFloat32Array = Wave.resonate(Wave.pink(SECONDS, _random(number)), [
		Vector3(520.0, 1.6, 1.0), Vector3(1900.0, 1.8, 0.35), Vector3(4200.0, 1.2, 0.12)
	], 0.0)
	data = Wave.levelled(data, 0.16, 4.0)
	var phase: float = 0.0
	for index: int in data.size():
		var share: float = float(index) / data.size()
		var speed: float = smoothstep(0.0, 0.2, share) * (1.0 - smoothstep(0.62, 0.86, share))
		phase += TAU * pitch * (0.5 + 0.5 * speed) / Wave.RATE
		data[index] = (data[index] + (sin(phase) + 0.4 * sin(phase * 2.0) + 0.2 * sin(phase * 5.0)) * 0.05) * speed
	Wave.mix(data, _knock(96.0, 0.05, number + 10), 0.8, 0.22)
	return _once(data, 0.6)


## Tür in Scharnieren: Klinke und Schwung beim Öffnen, dumpfer Schlag beim Schließen.
static func hinged_door(is_opening: bool) -> AudioStreamWAV:
	var data: PackedFloat32Array = Wave.silence(0.8)
	if is_opening:
		Wave.mix(data, _knock(1500.0, 0.012, 821), 0.0, 0.4)
		Wave.mix(data, _knock(780.0, 0.02, 822), 0.05, 0.35)
		var swing: PackedFloat32Array = Wave.filter(Wave.pink(0.6, _random(823)), Biquad.band(340.0, 0.8))
		Wave.multiply(swing, Wave.envelope(0.6, [Vector2(0.0, 0.0), Vector2(0.2, 1.0), Vector2(0.6, 0.0)]))
		Wave.mix(data, Wave.peaked(swing, 1.0), 0.1, 0.14)
	else:
		Wave.mix(data, _knock(88.0, 0.08, 824), 0.42, 1.0)
		Wave.mix(data, _knock(1150.0, 0.014, 825), 0.44, 0.4)
	return _once(data, 0.6)


## Glöckchen über der Ladentür: ein paar unregelmäßige Schläge.
static func bell() -> AudioStreamWAV:
	const PARTIALS: PackedVector3Array = [
		Vector3(1.0, 1.0, 0.5), Vector3(2.32, 0.55, 0.34), Vector3(3.85, 0.4, 0.2), Vector3(5.9, 0.2, 0.1)
	]
	const STRIKES: PackedVector2Array = [
		Vector2(0.0, 1.0), Vector2(0.11, 0.55), Vector2(0.25, 0.7), Vector2(0.42, 0.32), Vector2(0.6, 0.18),
	]
	var data: PackedFloat32Array = Wave.silence(1.7)
	for stroke: Vector2 in STRIKES:
		var start: int = roundi(stroke.x * Wave.RATE)
		var count: int = data.size() - start
		for partial: Vector3 in PARTIALS:
			var step: float = TAU * 1720.0 * partial.x / Wave.RATE
			var factor: float = exp(-1.0 / (partial.z * Wave.RATE))
			var level: float = stroke.y * partial.y
			for index: int in count:
				level *= factor
				data[start + index] += sin(step * index) * level * minf(1.0, index / 40.0) * minf(1.0, (count - index) / 3000.0)
	return _once(data, 0.5)


## Kühlregale: Brummen der Verdichter und Rauschen der Lüfter.
static func fridges() -> AudioStreamWAV:
	return _drone(831, 380.0, [
		Vector2(50.0, 0.05), Vector2(100.0, 0.07), Vector2(150.0, 0.025), Vector2(200.0, 0.03), Vector2(300.0, 0.012)
	])


## Lüftung eines großen Raums.
static func ventilation() -> AudioStreamWAV:
	return _drone(832, 240.0, [Vector2(48.0, 0.012), Vector2(96.0, 0.008)])


static func scanner() -> AudioStreamWAV:
	const SECONDS: float = 0.13
	var data: PackedFloat32Array = Wave.silence(SECONDS)
	for index: int in data.size():
		var time: float = float(index) / Wave.RATE
		var level: float = minf(1.0, time / 0.003) * minf(1.0, maxf(0.0, 0.09 - time) / 0.008)
		data[index] = (sin(TAU * 1980.0 * time) + 0.15 * sin(TAU * 5940.0 * time)) * level
	return _once(data, 0.4)


## Schleife von vier Sekunden; alle Töne haben darin ganze Schwingungen.
static func _drone(number: int, pitch: float, hums: PackedVector2Array) -> AudioStreamWAV:
	const SECONDS: float = 4.0
	var data: PackedFloat32Array = Wave.filter(Wave.pink(SECONDS, _random(number)), Biquad.band(pitch, 0.45), true)
	data = Wave.levelled(data, 0.1, 4.0)
	for hum: Vector2 in hums:
		for index: int in data.size():
			data[index] += sin(TAU * hum.x * index / Wave.RATE) * hum.y
	return Wave.to_stream(Wave.levelled(data, 0.13), true)


static func _knock(pitch: float, fall: float, number: int) -> PackedFloat32Array:
	var seconds: float = maxf(fall * 7.0, 0.06)
	var data: PackedFloat32Array = Wave.noise(seconds, _random(number))
	Wave.multiply(data, Wave.decay(seconds, 0.0004, fall * 0.3))
	data = Wave.resonate(data, [Vector3(pitch, 4.0, 1.0), Vector3(pitch * 2.3, 5.0, 0.4)], 0.08)
	Wave.multiply(data, Wave.decay(seconds, 0.0004, fall))
	return Wave.peaked(data, 1.0)


static func _random(number: int) -> RandomNumberGenerator:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = number
	return random


static func _once(data: PackedFloat32Array, highest: float) -> AudioStreamWAV:
	return Wave.to_stream(Wave.peaked(data, highest), false)
