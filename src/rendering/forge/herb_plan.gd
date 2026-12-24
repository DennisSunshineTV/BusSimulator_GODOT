class_name HerbPlan
extends PartPlan
## Büschel aus Gras, Getreide, Blumen oder Farn für die Bodendecke.

enum Kind { MEADOW, LAWN, WHEAT, DAISY, DANDELION, POPPY, FERN }

## Kantenlänge des Bildes je Art.
const SIZES: PackedFloat32Array = [0.62, 0.3, 0.95, 0.5, 0.36, 0.6, 0.85]
## Genutzter Anteil der Bildhöhe je Art.
const CROPS: PackedFloat32Array = [1.0, 0.36, 1.0, 1.0, 1.0, 1.0, 1.0]

var kind: Kind


func _init(p_kind: Kind) -> void:
	kind = p_kind
	size = SIZES[kind]


func grow(seed_value: int) -> PackedFloat32Array:
	parts = PackedFloat32Array()
	_random.seed = seed_value
	match kind:
		Kind.MEADOW:
			_add_blades(64, Vector2(0.16, 0.42), 0.0021, 0.16)
			for stem: int in 9:
				_add_panicle(_random.randf_range(0.42, 0.585))
		Kind.LAWN:
			_add_blades(120, Vector2(0.03, 0.095), 0.0013, 0.06)
			for leaf: int in 9:
				_add_clover(_random.randf_range(0.02, 0.045))
		Kind.WHEAT:
			_add_blades(26, Vector2(0.3, 0.62), 0.0042, 0.5)
			for stem: int in 17:
				_add_ear(_random.randf_range(0.66, 0.86))
		Kind.DAISY:
			_add_blades(34, Vector2(0.1, 0.3), 0.0019, 0.1)
			for stem: int in 9:
				_add_flower(_random.randf_range(0.2, 0.45), 0.019, 15.0, 0.34)
		Kind.DANDELION:
			_add_rosette(15, 0.15)
			for stem: int in 6:
				_add_flower(_random.randf_range(0.1, 0.27), 0.018, 17.0, 0.0)
		Kind.POPPY:
			_add_blades(24, Vector2(0.12, 0.34), 0.0022, 0.2)
			for stem: int in 7:
				_add_flower(_random.randf_range(0.3, 0.55), 0.031, 4.0, 0.2)
		Kind.FERN:
			_add_frond()
	return parts


## Fußpunkt auf der Grundlinie, zur Mitte hin dichter.
func _foot() -> Vector2:
	var side: float = _random.randf_range(-1.0, 1.0)
	return Vector2(size * (0.5 + 0.4 * side * lerpf(0.55, 1.0, absf(side))), size - 0.002)


## Gebogener Halm; gibt seine Spitze zurück.
func _add_blade(
	foot: Vector2, heading: float, length: float, half_width: float, level: float, mix_value: float
) -> Vector2:
	var tip: Vector2 = foot + Vector2.from_angle(heading) * length
	if not _is_inside(tip):
		heading = lerpf(heading, _UP, 0.7)
		tip = foot + Vector2.from_angle(heading) * length
		if not _is_inside(tip):
			return Vector2.INF
	# Halme neigen sich zur Seite, zu der sie wachsen.
	var bend: float = -signf(heading - _UP) * length * _random.randf_range(0.02, 0.13)
	bend = clampf(bend, -foot.x + _RIM, size - _RIM - foot.x)
	_add(
		Shape.BLADE, foot, tip, absf(bend) + half_width + 0.001, level,
		Vector2(bend, half_width), _random.randf_range(0.75, 1.2), mix_value
	)
	return tip


func _add_blades(count: int, lengths: Vector2, half_width: float, dry: float) -> void:
	for blade: int in count:
		var foot: Vector2 = _foot()
		var lean: float = (foot.x / size - 0.5) * 0.7 + _random.randfn(0.0, 0.17)
		var length: float = _random.randf_range(lengths.x, lengths.y)
		var mix_value: float = DRY if _random.randf() < dry else _random.randf()
		_add_blade(
			foot, _UP + lean, length, half_width * _random.randf_range(0.7, 1.25),
			_random.randf_range(0.0, 0.05), mix_value
		)


## Dünner Stängel; gibt Spitze und Richtung am Ende zurück.
func _add_stem(length: float, half_width: float, mix_value: float) -> Vector2:
	var foot: Vector2 = _foot()
	var lean: float = (foot.x / size - 0.5) * 0.35 + _random.randfn(0.0, 0.07)
	return _add_blade(foot, _UP + lean, length, half_width, _random.randf_range(0.02, 0.05), mix_value)


## Grasrispe: feine Äste mit Ährchen.
func _add_panicle(length: float) -> void:
	var tip: Vector2 = _add_stem(length, 0.0011, _random.randf_range(0.6, 1.0))
	if not tip.is_finite():
		return
	var is_ripe: bool = _random.randf() < 0.6
	for grain: int in 26:
		var share: float = grain / 25.0
		var side: float = 1.0 if grain % 2 == 0 else -1.0
		var root: Vector2 = tip + Vector2(0.0, share * 0.085)
		var reach: float = 0.004 + 0.02 * sin(PI * minf(share * 0.8 + 0.15, 1.0)) * _random.randf_range(0.5, 1.0)
		var end: Vector2 = root + Vector2(side * reach, -reach * 0.9)
		if _is_inside(end):
			_add(
				Shape.OVAL, end, end + Vector2(side * 0.0035, -0.0055), 0.0017,
				0.05 + _random.randf() * 0.01, Vector2.ZERO, _random.randf_range(0.8, 1.15),
				DRY if is_ripe else 1.0
			)


## Weizenhalm mit Ähre und kurzen Grannen.
func _add_ear(length: float) -> void:
	var tip: Vector2 = _add_stem(length, 0.0017, DRY)
	if not tip.is_finite():
		return
	var heading: float = _UP + _random.randf_range(-0.35, 0.35)
	var end: Vector2 = tip + Vector2.from_angle(heading) * 0.075
	if not _is_inside(end):
		return
	for grain: int in 16:
		var share: float = grain / 15.0
		var side: float = 1.0 if grain % 2 == 0 else -1.0
		var root: Vector2 = tip.lerp(end, share)
		var out: Vector2 = Vector2.from_angle(heading + side * 0.42)
		_add(
			Shape.OVAL, root, root + out * 0.0135, 0.0034, 0.06 + share * 0.004, Vector2(0.0, side * 0.3),
			_random.randf_range(0.88, 1.18), DRY
		)
		var awn: Vector2 = root + out * 0.012
		var awn_end: Vector2 = awn + Vector2.from_angle(heading + side * 0.2) * 0.02
		if _is_inside(awn_end):
			_add(Shape.BLADE, awn, awn_end, 0.0016, 0.058, Vector2(0.0, 0.0006), 1.1, DRY)


func _add_flower(length: float, radius: float, petals: float, center: float) -> void:
	var tip: Vector2 = _add_stem(length, 0.0014, _random.randf_range(0.3, 0.8))
	if not tip.is_finite():
		return
	tip = tip.clamp(Vector2(radius, radius), Vector2(size - radius, size - radius))
	_add(
		Shape.BLOSSOM, tip, tip + Vector2.UP * 0.001, radius * _random.randf_range(0.75, 1.1),
		0.08 + _random.randf() * 0.01, Vector2(petals, center), _random.randf_range(0.85, 1.1), 0.0
	)


## Dreiblättriges Kleeblatt auf kurzem Stiel.
func _add_clover(length: float) -> void:
	var tip: Vector2 = _add_stem(length, 0.0007, 0.6)
	if not tip.is_finite():
		return
	for leaf: int in 3:
		var out: Vector2 = Vector2.from_angle(_UP + (leaf - 1.0) * 1.9) * 0.0085
		if _is_inside(tip + out):
			_add(
				Shape.OVAL, tip, tip + out, 0.0042, 0.06, Vector2.ZERO,
				_random.randf_range(0.95, 1.2), _random.randf_range(0.2, 0.7)
			)


## Grundblätter am Boden, gezähnt und nach außen geneigt.
func _add_rosette(count: int, length: float) -> void:
	for leaf: int in count:
		var lean: float = lerpf(-1.25, 1.25, leaf / (count - 1.0)) + _random.randf_range(-0.12, 0.12)
		var foot: Vector2 = Vector2(size * 0.5 + lean * 0.02, size - 0.003)
		var tip: Vector2 = foot + Vector2.from_angle(_UP + lean) * length * _random.randf_range(0.6, 1.1)
		if _is_inside(tip):
			_add(
				Shape.LOBED, foot, tip, foot.distance_to(tip) * 0.15, _random.randf_range(0.0, 0.03),
				Vector2(0.1, 0.0), _random.randf_range(0.85, 1.15), _random.randf()
			)


## Ein Farnwedel mit Fiederpaaren, die zur Spitze kleiner werden.
func _add_frond() -> void:
	const PAIRS: int = 25
	var place: Vector2 = Vector2(size * 0.5, size - 0.002)
	var heading: float = _UP
	var step: float = size * 0.95 / PAIRS
	for pair: int in PAIRS:
		heading += _random.randf_range(-0.012, 0.012)
		var next: Vector2 = place + Vector2.from_angle(heading) * step
		var share: float = (pair + 1.0) / PAIRS
		_add(
			Shape.BLADE, place, next + (next - place) * 0.4, 0.004, 0.03,
			Vector2(0.0, lerpf(0.0034, 0.0012, share)), 0.85, 1.0
		)
		if share > 0.16:
			var spread: float = sin(PI * pow((share - 0.16) / 0.84, 0.62)) * 0.86 + 0.1 * (1.0 - share)
			var length: float = size * 0.23 * spread
			for side: float in [-1.0, 1.0] as Array[float]:
				var out: Vector2 = Vector2.from_angle(heading + side * lerpf(1.35, 0.85, share))
				var tip: Vector2 = next + out * length * _random.randf_range(0.93, 1.05)
				if length > 0.008 and _is_inside(tip):
					_add(
						Shape.PINNA, next, tip, minf(length * 0.21, 0.017), _random.randf_range(0.0, 0.02),
						Vector2(0.0, _random.randf_range(-0.2, 0.2)), _random.randf_range(0.88, 1.1),
						clampf(share * 0.7 + _random.randf_range(-0.1, 0.3), 0.0, 1.0)
					)
		place = next
