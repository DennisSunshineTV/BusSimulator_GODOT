class_name Biquad
extends RefCounted
## Beiwerte digitaler Filter zweiter Ordnung für [method Wave.filter]:
## b0, b1, b2, a1, a2, bezogen auf a0.


static func low(frequency: float, quality: float = 0.707) -> PackedFloat32Array:
	var angle: float = _angle(frequency)
	var width: float = sin(angle) / (2.0 * quality)
	var middle: float = cos(angle)
	return _scaled((1.0 - middle) * 0.5, 1.0 - middle, (1.0 - middle) * 0.5, 1.0 + width, -2.0 * middle, 1.0 - width)


static func high(frequency: float, quality: float = 0.707) -> PackedFloat32Array:
	var angle: float = _angle(frequency)
	var width: float = sin(angle) / (2.0 * quality)
	var middle: float = cos(angle)
	return _scaled((1.0 + middle) * 0.5, -1.0 - middle, (1.0 + middle) * 0.5, 1.0 + width, -2.0 * middle, 1.0 - width)


## Bandpass; in der Mitte bleibt die Lautstärke gleich.
static func band(frequency: float, quality: float) -> PackedFloat32Array:
	var angle: float = _angle(frequency)
	var width: float = sin(angle) / (2.0 * quality)
	return _scaled(width, 0.0, -width, 1.0 + width, -2.0 * cos(angle), 1.0 - width)


## Hebt oder senkt einen Bereich um [param decibel].
static func bell(frequency: float, quality: float, decibel: float) -> PackedFloat32Array:
	var angle: float = _angle(frequency)
	var width: float = sin(angle) / (2.0 * quality)
	var lift: float = pow(10.0, decibel / 40.0)
	var middle: float = cos(angle)
	return _scaled(
		1.0 + width * lift, -2.0 * middle, 1.0 - width * lift, 1.0 + width / lift, -2.0 * middle, 1.0 - width / lift
	)


static func _angle(frequency: float) -> float:
	return TAU * minf(frequency, Wave.RATE * 0.47) / Wave.RATE


static func _scaled(b0: float, b1: float, b2: float, a0: float, a1: float, a2: float) -> PackedFloat32Array:
	return [b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0]
