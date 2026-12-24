class_name CropPlan
extends HerbPlan
## Feldfrüchte: Getreide, Raps, Mais, Rüben und Kartoffeln.


func grow(seed_value: int) -> PackedFloat32Array:
	parts = PackedFloat32Array()
	_random.seed = seed_value
	match kind:
		Kind.WHEAT:
			_add_blades(26, Vector2(0.3, 0.62), 0.0042, 0.5)
			for stem: int in 17:
				_add_ear(_random.randf_range(0.66, 0.86))
		Kind.SPROUT:
			_add_blades(62, Vector2(0.2, 0.47), 0.0036, 0.03)
		Kind.BARLEY:
			_add_blades(24, Vector2(0.28, 0.55), 0.004, 0.55)
			for stem: int in 19:
				_add_nodding_ear(_random.randf_range(0.58, 0.8))
		Kind.RAPESEED, Kind.PODS:
			for stem: int in 6:
				_add_rape(stem / 5.0 - 0.5)
		Kind.MAIZE:
			for plant: int in 3:
				_add_maize(size * (0.24 + 0.26 * plant + _random.randf_range(-0.05, 0.05)))
		Kind.BEET:
			_add_beet()
		Kind.POTATO:
			for stem: int in 17:
				_add_haulm(stem / 16.0 * 2.0 - 1.0)
	return parts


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


## Gerste: Die Ähre hängt über und trägt lange Grannen.
func _add_nodding_ear(length: float) -> void:
	const GRAINS: int = 15
	var place: Vector2 = _add_stem(length, 0.0016, DRY)
	if not place.is_finite():
		return
	var side: float = 1.0 if _random.randf() < 0.5 else -1.0
	var heading: float = _UP
	var turn: float = side * _random.randf_range(0.07, 0.15)
	for grain: int in GRAINS:
		heading += turn
		var next: Vector2 = place + Vector2.from_angle(heading) * 0.0055
		if not _is_inside(next):
			return
		var lean: float = 0.4 if grain % 2 == 0 else -0.4
		var out: Vector2 = Vector2.from_angle(heading + lean)
		_add(
			Shape.OVAL, place, place + out * 0.012, 0.003, 0.06 + grain * 0.0003, Vector2.ZERO,
			_random.randf_range(0.88, 1.15), DRY
		)
		var awn_end: Vector2 = place + Vector2.from_angle(heading + lean * 0.35) * _random.randf_range(0.07, 0.11)
		if _is_inside(awn_end):
			_add(Shape.BLADE, place, awn_end, 0.0018, 0.056, Vector2(0.0, 0.0008), 1.12, DRY)
		place = next


## Verzweigter Rapsstängel; oben gelbe Blüten oder schmale Schoten.
func _add_rape(offset: float) -> void:
	const BRANCHES: int = 7
	var foot: Vector2 = Vector2(size * (0.5 + 0.5 * offset), size - 0.004)
	var height: float = size * _random.randf_range(0.8, 0.93)
	var top: Vector2 = foot + Vector2(_random.randf_range(-0.05, 0.05), -height)
	top.x = clampf(top.x, 0.06, size - 0.06)
	_add(Shape.BLADE, foot, top, 0.009, 0.02, Vector2(0.0, 0.0055), 0.95, 0.7)
	for leaf: int in 5:
		var share: float = 0.12 + leaf * 0.11
		var side: float = 1.0 if leaf % 2 == 0 else -1.0
		var root: Vector2 = foot.lerp(top, share)
		var tip: Vector2 = root + Vector2(side * _random.randf_range(0.1, 0.17), -_random.randf_range(0.0, 0.09))
		if _is_inside(tip):
			_add(
				Shape.LOBED, root, tip, 0.033, 0.03 + leaf * 0.002, Vector2(-0.2, 0.0),
				_random.randf_range(0.8, 1.05), _random.randf_range(0.0, 0.5)
			)
	for branch: int in BRANCHES:
		var share: float = lerpf(0.55, 1.0, branch / (BRANCHES - 1.0))
		var side: float = 1.0 if branch % 2 == 0 else -1.0
		var root: Vector2 = foot.lerp(top, share)
		var reach: float = lerpf(0.3, 0.06, (share - 0.55) / 0.45)
		var tip: Vector2 = root + Vector2(side * reach * 0.55, -reach)
		tip = tip.clamp(Vector2(0.03, 0.03), Vector2(size - 0.03, size))
		if root.distance_to(tip) > 0.02:
			_add(Shape.BLADE, root, tip, 0.006, 0.035, Vector2(side * -0.01, 0.0028), 1.0, 0.8)
		if kind == Kind.RAPESEED:
			_add_raceme(tip)
		else:
			_add_pods(root, tip)


## Traube aus gelben Kreuzblüten.
func _add_raceme(tip: Vector2) -> void:
	for flower: int in 12:
		var spread: Vector2 = Vector2(_random.randfn(0.0, 0.02), _random.randf_range(-0.035, 0.05))
		var at: Vector2 = (tip + spread).clamp(Vector2(0.02, 0.02), Vector2(size - 0.02, size - 0.02))
		_add(
			Shape.BLOSSOM, at, at + Vector2.UP * 0.001, _random.randf_range(0.0105, 0.0145),
			0.09 + _random.randf() * 0.02, Vector2(4.0, 0.0), _random.randf_range(0.62, 1.1), 0.0
		)


func _add_pods(root: Vector2, tip: Vector2) -> void:
	for pod: int in 13:
		var side: float = 1.0 if pod % 2 == 0 else -1.0
		var at: Vector2 = root.lerp(tip, 0.25 + 0.75 * pod / 12.0)
		var end: Vector2 = at + Vector2(side * _random.randf_range(0.025, 0.04), -_random.randf_range(0.03, 0.055))
		if _is_inside(end):
			_add(
				Shape.BLADE, at, end, 0.004, 0.05 + _random.randf() * 0.01, Vector2(0.0, 0.0024),
				_random.randf_range(0.9, 1.15), _random.randf_range(0.5, 1.0)
			)


## Maispflanze mit überhängenden Blättern, Kolben und Rispe.
func _add_maize(x: float) -> void:
	const LEAVES: int = 13
	var height: float = size * _random.randf_range(0.82, 0.9)
	var foot: Vector2 = Vector2(x, size - 0.004)
	var top: Vector2 = Vector2(x + _random.randf_range(-0.04, 0.04), size - height)
	_add(Shape.BLADE, foot, top, 0.016, 0.02, Vector2(0.0, 0.015), 1.0, 0.8)
	for leaf: int in LEAVES:
		var share: float = lerpf(0.06, 0.93, leaf / (LEAVES - 1.0))
		var side: float = 1.0 if leaf % 2 == 0 else -1.0
		var root: Vector2 = foot.lerp(top, share)
		var length: float = lerpf(0.5, 0.78, sin(PI * share)) * _random.randf_range(0.85, 1.1)
		var rise: float = lerpf(0.12, 0.62, share) + _random.randf_range(-0.12, 0.12)
		var tip: Vector2 = root + Vector2(side, -rise).normalized() * length
		tip.x = clampf(tip.x, 0.02, size - 0.02)
		tip.y = maxf(tip.y, 0.02)
		var bow: float = -side * length * _random.randf_range(0.1, 0.2)
		_add(
			Shape.BLADE, root, tip, absf(bow) + 0.034, 0.03 + _random.randf() * 0.03, Vector2(bow, 0.031),
			_random.randf_range(0.82, 1.15), _random.randf_range(0.1, 0.9)
		)
	var cob: Vector2 = foot.lerp(top, _random.randf_range(0.42, 0.5))
	_add(
		Shape.OVAL, cob, cob + Vector2(0.07, -0.21), 0.032, 0.075, Vector2.ZERO, 1.1, 0.9
	)
	for ray: int in 9:
		var out: Vector2 = Vector2.from_angle(_UP + lerpf(-0.6, 0.6, ray / 8.0)) * _random.randf_range(0.14, 0.21)
		if _is_inside(top + out):
			_add(Shape.BLADE, top, top + out, 0.006, 0.07, Vector2(0.0, 0.0045), 1.05, DRY)


## Zuckerrübe: aufrechte, große Blätter auf hellen Stielen.
func _add_beet() -> void:
	const LEAVES: int = 26
	for leaf: int in LEAVES:
		var lean: float = lerpf(-1.15, 1.15, leaf / (LEAVES - 1.0)) + _random.randf_range(-0.12, 0.12)
		var foot: Vector2 = Vector2(size * (0.5 + lean * 0.06), size - 0.003)
		var length: float = size * _random.randf_range(0.5, 0.86) * lerpf(1.0, 0.8, absf(lean) / 1.2)
		var out: Vector2 = Vector2.from_angle(_UP + lean * 0.8)
		var neck: Vector2 = foot + out * length * 0.45
		var tip: Vector2 = foot + out * length
		if not _is_inside(tip):
			continue
		var level: float = _random.randf_range(0.0, 0.04)
		_add(Shape.BLADE, foot, neck, 0.007, level, Vector2(0.0, 0.006), 1.25, 1.0)
		_add(
			Shape.OVAL, neck, tip, _random.randf_range(0.04, 0.058), level + 0.004,
			Vector2(_random.randf_range(-0.3, 0.2), _random.randf_range(-0.3, 0.3)),
			_random.randf_range(0.75, 1.15), _random.randf()
		)


## Kartoffelkraut: Stängel mit gefiederten Blättern, vereinzelt weiße Blüten.
func _add_haulm(lean: float) -> void:
	var foot: Vector2 = Vector2(size * (0.5 + lean * 0.12), size - 0.003)
	var length: float = size * _random.randf_range(0.5, 0.9) * lerpf(1.0, 0.75, absf(lean))
	var out: Vector2 = Vector2.from_angle(_UP + lean * 0.9)
	var tip: Vector2 = foot + out * length
	if not _is_inside(tip):
		return
	var level: float = _random.randf_range(0.0, 0.03)
	_add(Shape.BLADE, foot, tip, 0.005, level, Vector2(0.0, 0.0035), 0.95, 0.6)
	for pair: int in 6:
		var at: Vector2 = foot.lerp(tip, 0.3 + 0.7 * pair / 5.0)
		for side: float in [-1.0, 1.0] as Array[float]:
			var leaf: Vector2 = at + Vector2.from_angle(_UP + lean * 0.9 + side * 0.95) * _random.randf_range(0.045, 0.075)
			if _is_inside(leaf):
				_add(
					Shape.OVAL, at, leaf, _random.randf_range(0.015, 0.022), level + 0.006 + _random.randf() * 0.01,
					Vector2(_random.randf_range(-0.2, 0.2), side * 0.2), _random.randf_range(0.75, 1.15),
					_random.randf()
				)
	if _random.randf() < 0.3:
		for flower: int in 4:
			var at: Vector2 = tip + Vector2(_random.randf_range(-0.02, 0.02), _random.randf_range(-0.02, 0.015))
			if _is_inside(at + Vector2(signf(at.x - size * 0.5), -1.0) * 0.012):
				_add(
					Shape.BLOSSOM, at, at + Vector2.UP * 0.001, 0.011, 0.09, Vector2(5.0, 0.22), 1.0, 0.0
				)
