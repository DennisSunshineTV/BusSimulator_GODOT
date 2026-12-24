class_name TopMesher
extends RefCounted
## Oberteile: T-Shirt, Hemd, Pullover, Kapuzenpullover, Jacke und Mantel mit Ärmeln.


## Schnitt eines Oberteils; Längen in Metern bei 1,75 m Körpergröße.
class Cut:
	extends RefCounted
	var ease_width: float
	var hang: float
	## Saum: 0 am Hüftgelenk, negativ darunter.
	var hem: float
	var sleeve_ease: float
	## Ende des Ärmels: 1 Ellbogen, 2 Handgelenk.
	var sleeve_end: float = 1.96
	var matter: SkinBuilder.Matter = SkinBuilder.Matter.WOVEN
	var fold: float = 0.4
	var crumple: float = 0.003


const _SEGMENTS: int = 32
const _SLEEVE_SEGMENTS: int = 16
## Höhe des Halsausschnitts und seine Absenkung vorn.
const _NECK_LEVEL: float = 1.14
const _NECK_DIP: float = 0.034

var _skin: SkinBuilder
var _body: BodyProfile
var _shape: PersonShape
var _cut: Cut
var _h: float
var _is_open: bool


static func build(skin: SkinBuilder, body: BodyProfile) -> void:
	var mesher: TopMesher = TopMesher.new()
	mesher._skin = skin
	mesher._body = body
	mesher._shape = body.shape
	mesher._h = body.h
	mesher._cut = cut_of(body.shape)
	mesher._is_open = body.shape.is_top_open
	mesher._add_trunk()
	mesher._add_collar()
	for side: int in 2:
		mesher._add_sleeve(side)


static func cut_of(shape: PersonShape) -> Cut:
	var cut: Cut = Cut.new()
	match shape.top:
		PersonShape.Top.TSHIRT:
			_fill(cut, 0.012, 0.65, -0.07, 0.011)
			cut.sleeve_end = 0.62
		PersonShape.Top.SHIRT:
			_fill(cut, 0.013, 0.72, -0.1, 0.01)
			cut.fold = 0.55
		PersonShape.Top.SWEATER:
			_fill(cut, 0.019, 0.6, -0.05, 0.013)
			cut.matter = SkinBuilder.Matter.KNIT
		PersonShape.Top.HOODIE:
			_fill(cut, 0.026, 0.85, -0.05, 0.017)
			cut.fold = 0.7
			cut.crumple = 0.005
		PersonShape.Top.JACKET:
			_fill(cut, 0.03, 0.92, -0.06, 0.02)
			cut.matter = SkinBuilder.Matter.SHELL
			cut.fold = 0.75
			cut.crumple = 0.005
		PersonShape.Top.COAT:
			_fill(cut, 0.032, 0.88, -0.66, 0.02)
			cut.fold = 0.35
	return cut


static func _fill(cut: Cut, ease_width: float, hang: float, hem: float, sleeve_ease: float) -> void:
	cut.ease_width = ease_width
	cut.hang = hang
	cut.hem = hem
	cut.sleeve_ease = sleeve_ease


## Punkt auf der Kleidung, [param lift] Meter darüber; für Riemen und Taschen.
static func surface_point(body: BodyProfile, level: float, angle: float, lift: float) -> Vector3:
	var mesher: TopMesher = TopMesher.new()
	mesher._body = body
	mesher._shape = body.shape
	mesher._h = body.h
	mesher._cut = cut_of(body.shape)
	return mesher._ring(level, lift).at(angle)


func _ring(level: float, extra: float = 0.0) -> SkinBuilder.Ring:
	var ring: SkinBuilder.Ring = _body.trunk_ring(
		maxf(level, -0.1), _cut.ease_width + extra, _cut.hang if level < 0.72 else 0.0
	)
	if level < -0.1:
		# Unterhalb der Hüfte fällt der Stoff leicht ausgestellt.
		var drop: float = -0.1 - level
		ring.center.y = _body.height_of(level)
		ring.width += drop * 0.018 * _h
		ring.ahead += drop * 0.022 * _h
		ring.behind += drop * 0.01 * _h
	# Über dem Gesäß liegt der Stoff auf der Hose auf.
	ring.behind += 0.007 * smoothstep(0.3, 0.05, level)
	ring.width += 0.004 * smoothstep(0.3, 0.05, level)
	ring.legs = smoothstep(0.12, -0.5, level) * 0.9
	# Zum Hals hin steigt der Stoff hinten höher als vorn.
	ring.dip = _NECK_DIP * _h * smoothstep(0.88, 1.12, level)
	ring.with_folds(
		_cut.crumple * smoothstep(0.75, 0.35, level), _cut.fold * (0.35 + 0.65 * smoothstep(0.8, 0.3, level))
	)
	return ring


func _add_trunk() -> void:
	const LEVELS: PackedFloat32Array = [
		1.1, 1.05, 1.0, 0.94, 0.87, 0.8, 0.74, 0.68, 0.61, 0.53, 0.44, 0.35, 0.26, 0.17, 0.08, 0.0,
	]
	var at_neck: float = _body.height_of(_NECK_LEVEL)
	var collar: float = 0.012 if _cut.ease_width < 0.02 else 0.02
	var rings: Array[SkinBuilder.Ring] = [
		_neck_ring(at_neck - 0.012, -0.004).shaded(0.75 if _shape.top == PersonShape.Top.SHIRT else 0.35),
		_neck_ring(at_neck, collar),
	]
	for level: float in LEVELS:
		rings.append(_ring(level))
	var level: float = -0.09
	while level > _cut.hem + 0.03:
		rings.append(_ring(level))
		level -= 0.11
	var is_ribbed: bool = _shape.top in [PersonShape.Top.SWEATER, PersonShape.Top.HOODIE]
	if is_ribbed:
		# Der Stoff wölbt sich über das Bündchen.
		rings.append(_ring(_cut.hem + 0.012, -0.006))
	else:
		rings.append(_ring(_cut.hem))
		_fold_in(rings, 0.008)
	for ring: SkinBuilder.Ring in rings:
		ring.gap = _opening(ring.center.y)
	var part: SkinBuilder.Part = SkinBuilder.Part.FRONT
	if _shape.top == PersonShape.Top.SHIRT or _shape.top == PersonShape.Top.COAT:
		part = SkinBuilder.Part.BUTTONS
	elif _shape.top == PersonShape.Top.JACKET:
		part = SkinBuilder.Part.ZIP
	_skin.tube(rings, _SEGMENTS, _cut.matter, _shape.top_color, part)
	if _is_open or _shape.top == PersonShape.Top.SHIRT:
		_add_inner()
	if is_ribbed:
		var band: Array[SkinBuilder.Ring] = [
			_ring(_cut.hem + 0.03, -0.012), _ring(_cut.hem - 0.005, -0.008), _ring(_cut.hem - 0.05, -0.009), _ring(_cut.hem - 0.09, -0.012),
		]
		for ring: SkinBuilder.Ring in band:
			ring.with_folds(0.0, 0.1)
		_add_band(band)


## Halber Öffnungswinkel vorn in einer Höhe.
func _opening(y: float) -> float:
	var level: float = (y - _body.height_of(0.0)) / (_body.height_of(1.0) - _body.height_of(0.0))
	if _is_open:
		return 0.2 + 0.16 * smoothstep(0.5, 1.1, level) + 0.05 * smoothstep(0.4, -0.1, level)
	if _shape.top == PersonShape.Top.SHIRT:
		return 0.34 * smoothstep(0.93, 1.12, level)
	return 0.0


## Umgeschlagener Saum: gibt dem Stoff Dicke und verdeckt den Blick hinein.
static func _fold_in(rings: Array[SkinBuilder.Ring], thickness: float) -> void:
	var last: SkinBuilder.Ring = rings[-1]
	var out: Vector3 = last.side.cross(last.front)
	for step: int in 2:
		var ring: SkinBuilder.Ring = SkinBuilder.ring(
			last.center + out * (0.002 if step == 0 else 0.05), last.width - thickness * (step + 0.6),
			last.ahead - thickness * (step + 0.6), last.behind - thickness * (step + 0.6), last.bone
		)
		ring.side = last.side
		ring.front = last.front
		ring.power = last.power
		ring.between(last.other, last.blend)
		ring.legs = last.legs
		ring.shoulders = last.shoulders
		ring.shade = 0.75 if step == 0 else 0.25
		rings.append(ring)


func _add_band(rings: Array[SkinBuilder.Ring]) -> void:
	_fold_in(rings, 0.006)
	_skin.tube(rings, _SEGMENTS, SkinBuilder.Matter.KNIT, _shape.top_color, SkinBuilder.Part.RIB)


## Was unter einer offenen Jacke oder am offenen Kragen zu sehen ist.
func _add_inner() -> void:
	const HALF: float = 1.25
	const COLUMNS: int = 13
	var is_shirt: bool = _shape.top == PersonShape.Top.SHIRT
	var points: PackedVector3Array = []
	var blends: PackedFloat32Array = []
	var to: float = 0.75 if is_shirt else -0.09
	var rows: int = 7 if is_shirt else 16
	for row: int in rows:
		var level: float = lerpf(1.1, to, row / float(rows - 1))
		for column: int in COLUMNS:
			var angle: float = lerpf(-HALF, HALF, column / float(COLUMNS - 1))
			var lift: float = 0.003 if is_shirt else 0.011
			var ring: SkinBuilder.Ring = _body.trunk_ring(level, lift, 0.5)
			ring.dip = _NECK_DIP * _h * smoothstep(0.88, 1.12, level)
			points.append(ring.at(angle))
			blends.append(smoothstep(0.62, 0.3, level))
	var is_skin: bool = is_shirt and _shape.inner_color.v < 0.8
	_skin.sheet(
		points, COLUMNS, _shape.skin if is_skin else _shape.inner_color,
		SkinBuilder.Matter.SKIN if is_skin else SkinBuilder.Matter.WOVEN, points, SkinBuilder.Part.PLAIN,
		[PersonRig.Bone.CHEST, PersonRig.Bone.HIPS], blends
	)
	if not is_shirt:
		_add_band_at_neck(0.003, _shape.inner_color, SkinBuilder.Matter.WOVEN)


## Ring um den Hals, vorn abgesenkt wie der Halsausschnitt.
func _neck_ring(height: float, spread: float, dip: float = 1.0) -> SkinBuilder.Ring:
	var radius: float = _body.neck_radius() + spread
	var ring: SkinBuilder.Ring = SkinBuilder.ring(
		_body.neck_at(height), radius, radius * 0.98, radius * 1.02, PersonRig.Bone.CHEST
	)
	ring.dip = _NECK_DIP * _h * dip
	ring.fold = 0.15
	return ring.between(PersonRig.Bone.NECK, 0.4)


## Bündchen um den Halsausschnitt.
func _add_band_at_neck(spread: float, color: Color, matter: SkinBuilder.Matter) -> void:
	var base: float = _body.height_of(_NECK_LEVEL)
	var rings: Array[SkinBuilder.Ring] = [
		_neck_ring(base - 0.004, -0.004).shaded(0.3), _neck_ring(base + 0.009, spread, 0.98),
		_neck_ring(base + 0.007, spread + 0.005), _neck_ring(base - 0.006, spread + 0.012, 1.02),
		_neck_ring(base - 0.015, spread + 0.016, 1.03),
	]
	_skin.tube(rings, 28, matter, color, SkinBuilder.Part.RIB)


func _add_collar() -> void:
	var base: float = _body.height_of(_NECK_LEVEL)
	match _shape.top:
		PersonShape.Top.TSHIRT, PersonShape.Top.SWEATER:
			_add_band_at_neck(0.006 if _shape.top == PersonShape.Top.TSHIRT else 0.01, _shape.top_color, _cut.matter)
		PersonShape.Top.SHIRT:
			_add_folded_collar(base, 0.034, 0.007, 0.22)
		PersonShape.Top.COAT:
			_add_folded_collar(base, 0.046, 0.013, 0.26)
		PersonShape.Top.JACKET:
			_add_standing_collar(base)
		PersonShape.Top.HOODIE:
			_add_band_at_neck(0.012, _shape.top_color, SkinBuilder.Matter.KNIT)
			CarryMesher.add_hood(_skin, _body, _shape.top_color, _cut.matter)


## Kragen, der innen aufsteht und außen umgeschlagen ist.
func _add_folded_collar(base: float, rise: float, spread: float, gap: float) -> void:
	var rings: Array[SkinBuilder.Ring] = [
		_neck_ring(base - 0.01, spread * 0.6).shaded(0.75), _neck_ring(base + rise * 0.6, spread * 0.7, 1.05).shaded(0.8),
		_neck_ring(base + rise, spread, 1.1), _neck_ring(base + rise * 0.94, spread + 0.007, 1.12),
		_neck_ring(base + rise * 0.4, spread + 0.016, 1.12), _neck_ring(base - rise * 0.2, spread + 0.03, 1.15),
		_neck_ring(base - rise * 0.24, spread + 0.024, 1.15).shaded(0.75),
	]
	for index: int in rings.size():
		rings[index].gap = gap + 0.12 * smoothstep(3.0, 5.0, index)
	_skin.tube(rings, 28, _cut.matter, _shape.top_color, SkinBuilder.Part.PLAIN)


func _add_standing_collar(base: float) -> void:
	var gap: float = 0.5 if _is_open else 0.06
	var rings: Array[SkinBuilder.Ring] = [
		_neck_ring(base - 0.024, 0.036), _neck_ring(base - 0.002, 0.021), _neck_ring(base + 0.034, 0.017, 0.8),
		_neck_ring(base + 0.041, 0.012, 0.78), _neck_ring(base + 0.034, 0.006, 0.8).shaded(0.6),
		_neck_ring(base - 0.01, 0.004).shaded(0.25),
	]
	for index: int in rings.size():
		rings[index].gap = gap + (0.12 if _is_open else 0.03) * smoothstep(0.0, 3.0, index)
	_skin.tube(rings, 28, _cut.matter, _shape.top_color, SkinBuilder.Part.PLAIN)


func _add_sleeve(side: int) -> void:
	var rings: Array[SkinBuilder.Ring] = _body.shoulder_rings(side, _cut.sleeve_ease)
	var flare: float = 0.007 if _shape.top == PersonShape.Top.TSHIRT else 0.0
	for share: float in [
		0.42, 0.52, 0.62, 0.72, 0.8, 0.87, 0.94, 1.0, 1.06, 1.13, 1.21, 1.32, 1.45, 1.58, 1.7, 1.8, 1.88, 1.96,
	] as Array[float]:
		if share > _cut.sleeve_end + 0.01:
			break
		var near_elbow: float = exp(-pow((share - 1.0) / 0.2, 2.0))
		var near_wrist: float = smoothstep(1.55, 1.9, share)
		var ring: SkinBuilder.Ring = _body.arm_ring(
			side, share, _cut.sleeve_ease * (1.0 - 0.35 * near_wrist) + flare * smoothstep(0.35, 0.62, share)
		)
		ring.with_folds(
			_cut.crumple * (0.4 + near_elbow + near_wrist * 0.8), _cut.fold * (0.4 + 0.6 * maxf(near_elbow, near_wrist))
		)
		rings.append(ring)
	var is_ribbed: bool = _shape.top in [PersonShape.Top.SWEATER, PersonShape.Top.HOODIE]
	if not is_ribbed:
		_fold_in(rings, 0.005)
	_skin.tube(rings, _SLEEVE_SEGMENTS, _cut.matter, _shape.top_color, SkinBuilder.Part.SEAMS)
	if is_ribbed or _shape.top == PersonShape.Top.SHIRT:
		var cuff: Array[SkinBuilder.Ring] = []
		for share: float in [1.8, 1.88, 1.99] as Array[float]:
			cuff.append(_body.arm_ring(side, share, 0.008 if is_ribbed else 0.0095))
		_fold_in(cuff, 0.004)
		_skin.tube(
			cuff, _SLEEVE_SEGMENTS, SkinBuilder.Matter.KNIT if is_ribbed else _cut.matter, _shape.top_color,
			SkinBuilder.Part.RIB if is_ribbed else SkinBuilder.Part.PLAIN
		)
	_add_bare_arm(side)


## Haut des Arms, soweit der Ärmel sie nicht verdeckt.
func _add_bare_arm(side: int) -> void:
	var rings: Array[SkinBuilder.Ring] = []
	var share: float = _cut.sleeve_end - 0.2
	while share < 1.995:
		rings.append(_body.arm_ring(side, share, 0.0).with_folds(0.0, 0.0))
		share += 0.07
	rings.append(_body.arm_ring(side, 2.0, 0.0).with_folds(0.0, 0.0))
	rings[0].shade = 0.4
	_skin.tube(rings, 14, SkinBuilder.Matter.SKIN, _shape.skin)
