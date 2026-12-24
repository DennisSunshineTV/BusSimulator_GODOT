class_name Scattering
extends RefCounted
## Himmelslicht auf der CPU, für Nebelfarbe, Umgebungslicht und Belichtung.
## Spiegelt die Formeln aus [code]scattering.gdshaderinc[/code].

const _PLANET: float = 6371000.0
const _RAYLEIGH: Vector3 = Vector3(6.6e-6, 13.5e-6, 31.0e-6)
const _MIE: float = 4.0e-6
const _RAYLEIGH_HEIGHT: float = 8000.0
const _MIE_HEIGHT: float = 1300.0
const _OZONE: Vector3 = Vector3(0.042, 0.032, 0.0032)
const _TOP: float = 70000.0
const _STEPS: int = 10
const _AFTERGLOW_HEIGHT: float = 50000.0
const _AFTERGLOW: float = 0.0003


static func _chapman(x: float, cosine: float) -> float:
	var k: float = sqrt(PI * 0.5 * x)
	if cosine >= 0.0:
		return k / ((k - 1.0) * cosine + 1.0)
	var x0: float = x * sqrt(maxf(1.0 - cosine * cosine, 0.0))
	return (
		2.0 * sqrt(PI * 0.5 * x0) * exp(minf(x - x0, 60.0)) - k / ((k - 1.0) * -cosine + 1.0)
	)


static func transmittance(height: float, cosine: float, turbidity: float) -> Vector3:
	var r: float = _PLANET + height
	var rayleigh: float = (
		_RAYLEIGH_HEIGHT * exp(-height / _RAYLEIGH_HEIGHT) * _chapman(r / _RAYLEIGH_HEIGHT, cosine)
	)
	var mie: float = _MIE_HEIGHT * exp(-height / _MIE_HEIGHT) * _chapman(r / _MIE_HEIGHT, cosine)
	var ozone_path: float = 1.0 / sqrt(1.0 - 0.9922 * maxf(1.0 - cosine * cosine, 0.0))
	ozone_path = ozone_path if cosine >= 0.0 else 22.64 - ozone_path
	var depth: Vector3 = (
		_RAYLEIGH * rayleigh + Vector3.ONE * _MIE * turbidity * 1.1 * mie + _OZONE * ozone_path
	)
	return _exp(-depth)


static func _exp(value: Vector3) -> Vector3:
	return Vector3(exp(value.x), exp(value.y), exp(value.z))


static func _henyey(cosine: float, g: float) -> float:
	return (1.0 - g * g) / (2.0 * TAU * pow(maxf(1.0 + g * g - 2.0 * g * cosine, 1e-4), 1.5))


## Leuchtdichte des klaren Himmels je Einheit Sonnenlicht.
static func radiance(view: Vector3, sun: Vector3, turbidity: float) -> Vector3:
	var up: float = maxf(view.y, 0.0)
	var reach: float = minf(
		sqrt(_PLANET * _PLANET * up * up + 2.0 * _PLANET * _TOP + _TOP * _TOP) - _PLANET * up,
		lerpf(600000.0, 950000.0, smoothstep(0.02, -0.06, sun.y))
	)
	var cosine: float = view.dot(sun)
	var phase_r: float = 0.0596831 * (1.0 + cosine * cosine)
	var phase_m: float = lerpf(_henyey(cosine, 0.76), _henyey(cosine, 0.2), 0.25)
	var depth: Vector3 = Vector3.ZERO
	var sum_r: Vector3 = Vector3.ZERO
	var sum_m: Vector3 = Vector3.ZERO
	var sum_glow: Vector3 = Vector3.ZERO
	var previous: float = 0.0
	for step: int in range(1, _STEPS + 1):
		var share: float = float(step) / _STEPS
		var next: float = reach * share * share
		var at: float = (previous + next) * 0.5
		var width: float = next - previous
		previous = next
		var height: float = 200.0 + at * up + at * at / (2.0 * _PLANET)
		var density_r: float = exp(-height / _RAYLEIGH_HEIGHT) * width
		var density_m: float = exp(-height / _MIE_HEIGHT) * width
		var extinction: Vector3 = (
			_RAYLEIGH * density_r + Vector3.ONE * _MIE * turbidity * 1.1 * density_m
		)
		var height_of_sun: float = Vector3(view.x * at, _PLANET, view.z * at).normalized().dot(sun)
		var through: Vector3 = _exp(-(depth + extinction * 0.5))
		var seen: Vector3 = transmittance(height, height_of_sun, turbidity) * through
		if sun.y < 0.1:
			sum_glow += (
				transmittance(height + _AFTERGLOW_HEIGHT, height_of_sun, turbidity) * through * density_r
			)
		sum_r += seen * density_r
		sum_m += seen * density_m
		depth += extinction
	return (
		_RAYLEIGH * (sum_r * (phase_r + 0.035) + sum_glow * _AFTERGLOW)
		+ sum_m * _MIE * turbidity * (phase_m + 0.03)
	)


## Mittlere Leuchtdichte der Himmelshalbkugel je Einheit Sonnenlicht.
static func ambient(sun: Vector3, turbidity: float) -> Vector3:
	var flat: Vector3 = Vector3(sun.x, 0.0, sun.z).normalized()
	if flat == Vector3.ZERO:
		flat = Vector3.RIGHT
	var side: Vector3 = Vector3(-flat.z, 0.0, flat.x)
	var total: Vector3 = radiance(Vector3.UP, sun, turbidity) * 0.3
	for direction: Vector3 in [flat, side, -flat] as Array[Vector3]:
		var weight: float = 0.35 if direction == side else 0.175
		total += radiance((direction + Vector3.UP * 0.6).normalized(), sun, turbidity) * weight
	return total
