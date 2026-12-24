class_name SprigPlan
extends PartPlan
## Lässt einen Zweig wachsen: Achsen, Seitentriebe, Blätter oder Nadeln. Der Fuß liegt unten
## in der Mitte der Kachel, der Zweig wächst nach oben.

## Halbe Dicken der Achsen je Ordnung.
const _TWIG_WIDTHS: PackedFloat32Array = [0.0052, 0.0028, 0.0018]
const _SHOOT_WIDTHS: PackedFloat32Array = [0.0055, 0.0026, 0.0016]
const _FROND_WIDTHS: PackedFloat32Array = [0.006, 0.0046, 0.0036, 0.003]
const _NEEDLES: PackedFloat32Array = [0.021, 0.02, 0.017]

var leaf_shape: Shape = Shape.OVAL
var leaf_length: float = 0.085
## Halbe Blattbreite je Blattlänge.
var leaf_slimness: float = 0.3
## Blattabstand am Trieb.
var leaf_spacing: float = 0.032
var leaf_angle: float = 0.95
var twig_angle: float = 0.75
## Abstand der Seitentriebe und ihre Länge im Verhältnis zur Achse.
var twig_spacing: float = 0.085
var twig_share: float = 0.6
var orders: int = 1
var wander: float = 0.07
## Triebe, die gemeinsam aus dem Fuß kommen, und ihre Spreizung.
var stems: int = 1
var spread: float = 0.62
## Anteil der Kachelbreite, über den sich die Füße verteilen.
var foot_spread: float = 0.0
## Anteil der Blattstellen mit Blüte.
var blossoms: float = 0.0
var blossom_radius: float = 0.016
var is_bare: bool = false


func grow(seed_value: int) -> PackedFloat32Array:
	# Neues Feld: Das vorige gehört bereits einem Rezept.
	parts = PackedFloat32Array()
	_random.seed = seed_value
	var foot: Vector2 = Vector2(size * 0.5, size)
	match leaf_shape:
		Shape.NEEDLES:
			_grow_shoot(foot, _UP, size * 0.96, 0, 0.0)
		Shape.SCALES:
			_grow_frond(foot, _UP, size * 0.93, 0, 0.0)
		_:
			for stem: int in stems:
				var lean: float = 0.0 if stems == 1 else lerpf(-spread, spread, stem / (stems - 1.0))
				var length: float = size * 0.9 * (1.0 - absf(lean) * 0.22)
				if stems > 3:
					length *= _random.randf_range(0.5, 1.02)
				var shift: float = 0.0 if stems == 1 else (stem / (stems - 1.0) - 0.5) * foot_spread * size
				_grow_twig(
					foot + Vector2(shift, 0.0), _UP + lean, length, 0, _random.randf_range(0.0, 0.02)
				)
	return parts


## Laubtrieb mit wechselständigen Blättern; [param order] 0 ist die Hauptachse.
func _grow_twig(from: Vector2, heading: float, length: float, order: int, height: float) -> void:
	var steps: int = maxi(3, roundi(length / leaf_spacing))
	var step_length: float = length / steps
	var thickness: float = _TWIG_WIDTHS[mini(order, 2)] * (0.5 if stems > 3 else 1.0)
	if is_bare:
		# Ohne Laub müssen auch feine Triebe aus der Entfernung sichtbar bleiben.
		thickness = maxf(thickness * 1.5, 0.0034)
	var side: float = 1.0 if _random.randf() < 0.5 else -1.0
	var twig_side: float = -side
	var twig_steps: int = maxi(1, roundi(twig_spacing * (0.8 if order > 0 else 1.0) / step_length))
	var place: Vector2 = from
	for step: int in steps:
		heading += _random.randf_range(-wander, wander)
		var next: Vector2 = place + Vector2.from_angle(heading) * step_length
		var share: float = (step + 1.0) / steps
		_add(
			Shape.TWIG, place, next, thickness * lerpf(1.0, 0.35, share), height, Vector2.ZERO,
			_random.randf_range(0.8, 1.15), 0.0
		)
		side = -side
		if order < orders and step % twig_steps == twig_steps - 1 and share < 0.94:
			var reach: float = length * twig_share * sin(PI * lerpf(0.26, 0.9, share))
			twig_side = -twig_side
			if reach > leaf_length:
				_grow_twig(
					next, heading + twig_side * twig_angle * _random.randf_range(0.8, 1.2),
					reach * _random.randf_range(0.8, 1.15), order + 1,
					height + _random.randf_range(-0.03, 0.03)
				)
		elif order > 0 or share > (0.35 if stems <= 3 else 0.12):
			_add_leaf(next, heading + side * leaf_angle, height, share)
		place = next
	_add_leaf(place, heading, height, 1.0)
	_add_leaf(place, heading + side * 0.7, height, 1.0)


func _add_leaf(at: Vector2, heading: float, height: float, share: float) -> void:
	if is_bare:
		# Knospen statt Blättern.
		if _random.randf() < 0.5:
			var bud: Vector2 = at + Vector2.from_angle(heading) * 0.006
			_add(Shape.TWIG, at, bud, 0.0016, height + 0.002, Vector2.ZERO, 0.8, 0.0)
		return
	if _random.randf() < blossoms:
		_add(
			Shape.BLOSSOM, at, at + Vector2.UP * 0.001, blossom_radius * _random.randf_range(0.8, 1.2),
			height + _random.randf_range(0.02, 0.04), Vector2.ZERO, _random.randf_range(0.85, 1.1), 0.0
		)
		return
	heading += _random.randf_range(-0.35, 0.35)
	var length: float = leaf_length * _random.randf_range(0.72, 1.16) * lerpf(1.0, 0.82, share)
	var stalk: Vector2 = at + Vector2.from_angle(heading) * length * 0.16
	var tip: Vector2 = stalk + Vector2.from_angle(heading + _random.randf_range(-0.2, 0.2)) * length
	if not _is_inside(tip):
		return
	var level: float = height + _random.randf_range(0.003, 0.03)
	_add(Shape.TWIG, at, stalk, 0.0009, level - 0.002, Vector2.ZERO, 1.1, 0.0)
	# Wenige Blätter zeigen ihre hellere Unterseite.
	var mix_value: float = _random.randf_range(0.1, 0.75) if _random.randf() < 0.9 else 1.0
	_add(
		leaf_shape, stalk, tip, length * leaf_slimness, level,
		Vector2(_random.randf_range(-0.5, 0.35), _random.randf_range(-0.45, 0.45)),
		_random.randf_range(0.82, 1.14), mix_value
	)


## Fichtenzweig: gegenständige Seitentriebe, zur Spitze hin kürzer.
func _grow_shoot(from: Vector2, heading: float, length: float, order: int, height: float) -> void:
	const STEP: float = 0.072
	var steps: int = maxi(2, roundi(length / STEP))
	var place: Vector2 = from
	var needle: float = _NEEDLES[mini(order, 2)]
	for step: int in steps:
		heading += _random.randf_range(-0.05, 0.05)
		var next: Vector2 = place + Vector2.from_angle(heading) * length / steps
		var share: float = (step + 1.0) / steps
		_add(
			Shape.TWIG, place, next, _SHOOT_WIDTHS[mini(order, 2)] * (1.0 - share * 0.6),
			height - 0.004, Vector2.ZERO, 0.9, 0.0
		)
		if order > 0 or share > 0.25:
			var overlap: Vector2 = (next - place) * 0.3
			_add(
				Shape.NEEDLES, place, next + overlap, needle, height, Vector2.ZERO,
				_random.randf_range(0.85, 1.12), clampf(share * 0.8 + _random.randf_range(-0.3, 0.2), 0.0, 1.0)
			)
		if order < 2 and share < 0.97:
			var reach: float = (length * (1.0 - share) + 0.07) * (0.6 if order == 0 else 0.36)
			for side: float in [-1.0, 1.0] as Array[float]:
				if reach > 0.045 and (order == 0 or step % 2 == 0):
					_grow_shoot(
						next, heading + side * _random.randf_range(0.85, 1.1),
						reach * _random.randf_range(0.8, 1.12), order + 1,
						height - _random.randf_range(0.0, 0.03)
					)
		place = next


## Flacher, fächerförmiger Wedel aus Schuppenblättern (Lebensbaum).
func _grow_frond(from: Vector2, heading: float, length: float, order: int, height: float) -> void:
	var steps: int = maxi(2, roundi(length / 0.035))
	var place: Vector2 = from
	var side: float = 1.0
	for step: int in steps:
		heading += _random.randf_range(-0.06, 0.06)
		var next: Vector2 = place + Vector2.from_angle(heading) * length / steps
		var share: float = (step + 1.0) / steps
		_add(
			Shape.SCALES if order > 0 else Shape.TWIG, place, next, _FROND_WIDTHS[order],
			height, Vector2.ZERO, _random.randf_range(0.82, 1.15), clampf(share + _random.randf_range(-0.4, 0.1), 0.0, 1.0)
		)
		side = -side
		if order < 3 and share < 0.96:
			var reach: float = (length * (1.0 - share) * 0.75 + 0.03) * (0.8 if order == 0 else 0.62)
			for branch: float in ([-1.0, 1.0] if order == 0 else [side]) as Array[float]:
				if reach > 0.022:
					_grow_frond(
						next, heading + branch * _random.randf_range(0.5, 0.75), reach, order + 1,
						height + _random.randf_range(-0.02, 0.02)
					)
		place = next
