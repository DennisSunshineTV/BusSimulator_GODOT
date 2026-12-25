class_name Wave
extends RefCounted
## Rechnet mit Klängen als Folge von Abtastwerten. Alle Funktionen laufen auf Arbeitsthreads.
##
## Schleifen entstehen nahtlos, weil Filter sie vorher schon einmal durchlaufen: Ihr Ende geht dann
## genau in ihren Anfang über.

const RATE: int = 44100
## So lange schwingen Filter ein, bevor eine Schleife beginnt.
const _SETTLE_SECONDS: float = 0.35


static func silence(seconds: float) -> PackedFloat32Array:
	var data: PackedFloat32Array = []
	data.resize(roundi(seconds * RATE))
	return data


static func noise(seconds: float, random: RandomNumberGenerator) -> PackedFloat32Array:
	var data: PackedFloat32Array = silence(seconds)
	for index: int in data.size():
		data[index] = random.randf() * 2.0 - 1.0
	return data


## Rauschen, dessen Höhen mit 3 dB je Oktave abfallen; näher an natürlichen Geräuschen.
static func pink(seconds: float, random: RandomNumberGenerator) -> PackedFloat32Array:
	var data: PackedFloat32Array = silence(seconds)
	var low: float = 0.0
	var middle: float = 0.0
	var high: float = 0.0
	var settle: int = roundi(_SETTLE_SECONDS * RATE)
	var white: PackedFloat32Array = noise(seconds, random)
	var count: int = data.size()
	for step: int in count + settle:
		var index: int = posmod(step - settle, count)
		var value: float = white[index]
		low = 0.99765 * low + value * 0.099046
		middle = 0.963 * middle + value * 0.2965164
		high = 0.57 * high + value * 1.0526913
		data[index] = (low + middle + high + value * 0.1848) * 0.25
	return data


## Mischt [param source] ab [param at] Sekunden dazu; in Schleifen läuft das Ende vorn weiter.
static func mix(
	target: PackedFloat32Array, source: PackedFloat32Array, at: float, gain: float, is_loop: bool = false
) -> void:
	var start: int = roundi(at * RATE)
	var count: int = target.size()
	for index: int in source.size():
		var place: int = start + index
		if place >= count:
			if not is_loop:
				return
			place %= count
		target[place] += source[index] * gain


static func scale(data: PackedFloat32Array, gain: float) -> PackedFloat32Array:
	for index: int in data.size():
		data[index] *= gain
	return data


static func multiply(data: PackedFloat32Array, by: PackedFloat32Array) -> PackedFloat32Array:
	for index: int in mini(data.size(), by.size()):
		data[index] *= by[index]
	return data


## Verlauf durch Stützpunkte (Sekunde, Wert), dazwischen weich.
static func envelope(seconds: float, points: PackedVector2Array) -> PackedFloat32Array:
	var data: PackedFloat32Array = silence(seconds)
	var part: int = 0
	for index: int in data.size():
		var time: float = float(index) / RATE
		while part < points.size() - 2 and time > points[part + 1].x:
			part += 1
		var a: Vector2 = points[part]
		var b: Vector2 = points[part + 1]
		data[index] = lerpf(a.y, b.y, smoothstep(a.x, b.x, time))
	return data


## Ausklang: steigt in [param attack] Sekunden und fällt je [param decay] Sekunden auf 37 %.
static func decay(seconds: float, attack: float, fall: float) -> PackedFloat32Array:
	var data: PackedFloat32Array = silence(seconds)
	var factor: float = exp(-1.0 / (fall * RATE))
	var level: float = 1.0
	var count: int = data.size()
	var fade: int = mini(count, 400)
	for index: int in count:
		level *= factor
		data[index] = level * minf(1.0, index / maxf(attack * RATE, 1.0)) * minf(1.0, (count - index) / float(fade))
	return data


## Wendet einen Filter aus [Biquad] an.
static func filter(data: PackedFloat32Array, factors: PackedFloat32Array, is_loop: bool = false) -> PackedFloat32Array:
	var b0: float = factors[0]
	var b1: float = factors[1]
	var b2: float = factors[2]
	var a1: float = factors[3]
	var a2: float = factors[4]
	var x1: float = 0.0
	var x2: float = 0.0
	var y1: float = 0.0
	var y2: float = 0.0
	var count: int = data.size()
	if is_loop:
		for step: int in range(-roundi(_SETTLE_SECONDS * RATE), 0):
			var early: float = data[posmod(step, count)]
			var answer: float = b0 * early + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
			x2 = x1
			x1 = early
			y2 = y1
			y1 = answer
	for index: int in count:
		var value: float = data[index]
		var result: float = b0 * value + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = value
		y2 = y1
		y1 = result
		data[index] = result
	return data


## Mehrere Resonanzen nebeneinander, je (Frequenz, Güte, Stärke), dazu [param dry] vom Original.
static func resonate(
	data: PackedFloat32Array, modes: PackedVector3Array, dry: float, is_loop: bool = false
) -> PackedFloat32Array:
	var result: PackedFloat32Array = scale(data.duplicate(), dry)
	for mode: Vector3 in modes:
		var ring: PackedFloat32Array = filter(data.duplicate(), Biquad.band(mode.x, mode.y), is_loop)
		for index: int in result.size():
			result[index] += ring[index] * mode.z
	return result


## Weiche Begrenzung; lässt laute Spitzen satt statt hart klingen.
static func saturate(data: PackedFloat32Array, drive: float) -> PackedFloat32Array:
	var gain: float = 1.0 / tanh(drive)
	for index: int in data.size():
		data[index] = tanh(data[index] * drive) * gain
	return data


static func peak(data: PackedFloat32Array) -> float:
	var highest: float = 0.0
	for value: float in data:
		highest = maxf(highest, absf(value))
	return highest


## Effektivwert, das Maß für die Lautheit.
static func power(data: PackedFloat32Array) -> float:
	var sum: float = 0.0
	for value: float in data:
		sum += value * value
	return sqrt(sum / maxi(data.size(), 1))


## Bringt den Klang auf einen Effektivwert, ohne dass Spitzen über [param highest] gehen.
static func levelled(data: PackedFloat32Array, wanted: float, highest: float = 0.95) -> PackedFloat32Array:
	return scale(data, minf(wanted / maxf(power(data), 0.000001), highest / maxf(peak(data), 0.000001)))


static func peaked(data: PackedFloat32Array, highest: float = 0.9) -> PackedFloat32Array:
	return scale(data, highest / maxf(peak(data), 0.000001))


## Fertiger Klang für die Abspieler. Mit [param right] wird er zweikanalig.
static func to_stream(
	data: PackedFloat32Array, is_loop: bool, right: PackedFloat32Array = []
) -> AudioStreamWAV:
	var is_stereo: bool = not right.is_empty()
	var width: int = 4 if is_stereo else 2
	var bytes: PackedByteArray = []
	bytes.resize(data.size() * width)
	for index: int in data.size():
		bytes.encode_s16(index * width, clampi(roundi(data[index] * 32767.0), -32768, 32767))
		if is_stereo:
			bytes.encode_s16(index * width + 2, clampi(roundi(right[index] * 32767.0), -32768, 32767))
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = is_stereo
	stream.data = bytes
	if is_loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = data.size()
	return stream
