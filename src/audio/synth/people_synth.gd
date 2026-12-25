class_name PeopleSynth
extends RefCounted
## Gemurmel und Schritte der Fahrgäste.

## Die ersten drei Formanten der Vokale a, e, i, o, u, ö.
const _VOWELS: PackedVector3Array = [
	Vector3(750.0, 1250.0, 2550.0), Vector3(430.0, 2050.0, 2650.0), Vector3(300.0, 2250.0, 3000.0),
	Vector3(450.0, 820.0, 2500.0), Vector3(330.0, 760.0, 2300.0), Vector3(440.0, 1500.0, 2250.0),
]


## Unterhaltungen im Bus: Silben ohne Worte, wie man sie aus ein paar Reihen Entfernung hört.
static func murmur() -> AudioStreamWAV:
	return Wave.to_stream(_murmur(201), true, _murmur(202))


static func _murmur(number: int) -> PackedFloat32Array:
	const SECONDS: float = 12.0
	const SPEAKERS: int = 4
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = number
	var data: PackedFloat32Array = Wave.silence(SECONDS)
	for speaker: int in SPEAKERS:
		var pitch: float = random.randf_range(95.0, 130.0) if speaker % 2 == 0 else random.randf_range(180.0, 225.0)
		var size: float = 1.0 if speaker % 2 == 0 else 1.16
		var gain: float = random.randf_range(0.35, 1.0)
		var at: float = random.randf() * 3.0
		while at < SECONDS:
			var syllables: int = random.randi_range(4, 13)
			for syllable: int in syllables:
				# Satzmelodie: am Anfang höher, zum Ende hin fallend.
				var melody: float = lerpf(1.12, 0.86, float(syllable) / syllables) * random.randf_range(0.94, 1.08)
				var length: float = random.randf_range(0.11, 0.21)
				Wave.mix(data, _syllable(length, pitch * melody, size, random), at, gain, true)
				at += length * random.randf_range(0.9, 1.12)
			at += random.randf_range(0.5, 2.6)
	Wave.filter(data, Biquad.low(2300.0), true)
	return Wave.levelled(data, 0.09)


static func _syllable(length: float, pitch: float, size: float, random: RandomNumberGenerator) -> PackedFloat32Array:
	var data: PackedFloat32Array = Wave.silence(length)
	var phase: float = 0.0
	for index: int in data.size():
		var share: float = float(index) / data.size()
		phase = fposmod(phase + pitch * (1.0 + 0.04 * sin(PI * share)) / Wave.RATE, 1.0)
		data[index] = (exp(-phase * 7.0) - 0.14 + random.randf_range(-0.05, 0.05)) * sin(PI * pow(share, 0.7))
	var vowel: Vector3 = _VOWELS[random.randi() % _VOWELS.size()] * size
	data = Wave.resonate(data, [
		Vector3(vowel.x, 6.0, 1.0), Vector3(vowel.y, 9.0, 0.55), Vector3(vowel.z, 10.0, 0.25)
	], 0.02)
	if random.randf() < 0.45:
		var burst: PackedFloat32Array = Wave.filter(Wave.noise(0.05, random), Biquad.band(random.randf_range(1900.0, 3800.0), 1.2))
		Wave.mix(data, Wave.multiply(burst, Wave.decay(0.05, 0.004, 0.016)), 0.0, 0.16)
	return Wave.levelled(data, 0.2, 2.0)


## Schritt auf dem Wagenboden oder auf Pflaster.
static func step(is_inside: bool) -> AudioStreamWAV:
	const SECONDS: float = 0.24
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 210 if is_inside else 211
	var heel: PackedFloat32Array = Wave.multiply(Wave.noise(SECONDS, random), Wave.decay(SECONDS, 0.001, 0.007))
	heel = Wave.resonate(heel, [
		Vector3(95.0 if is_inside else 150.0, 2.0, 1.6), Vector3(310.0, 2.5, 0.7), Vector3(1400.0, 2.0, 0.3 if is_inside else 0.7)
	], 0.04)
	heel = Wave.peaked(heel, 1.0)
	var sole: PackedFloat32Array = Wave.filter(Wave.noise(0.12, random), Biquad.band(2600.0, 0.8))
	Wave.multiply(sole, Wave.decay(0.12, 0.02, 0.025))
	Wave.mix(heel, Wave.peaked(sole, 1.0), 0.06, 0.16 if is_inside else 0.3)
	return Wave.to_stream(Wave.peaked(heel, 0.8), false)
