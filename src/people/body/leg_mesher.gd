class_name LegMesher
extends RefCounted
## Hosen, Röcke, nackte Beine und Schuhe.

const _SEGMENTS: int = 20

var _skin: SkinBuilder
var _body: BodyProfile
var _shape: PersonShape
var _h: float
var _matter: SkinBuilder.Matter


static func build(skin: SkinBuilder, body: BodyProfile) -> void:
	var mesher: LegMesher = LegMesher.new()
	mesher._skin = skin
	mesher._body = body
	mesher._shape = body.shape
	mesher._h = body.h
	mesher._matter = (
		SkinBuilder.Matter.DENIM if body.shape.bottom == PersonShape.Bottom.JEANS else SkinBuilder.Matter.WOVEN
	)
	if body.shape.bottom == PersonShape.Bottom.SKIRT:
		mesher._add_skirt()
	else:
		mesher._add_seat()
	for side: int in 2:
		match body.shape.bottom:
			PersonShape.Bottom.SKIRT:
				mesher._add_bare_leg(side, 0.2, not body.shape.has_tights)
			PersonShape.Bottom.SHORTS:
				mesher._add_trouser_leg(side, 0.86)
				mesher._add_bare_leg(side, 0.6, true)
			_:
				mesher._add_trouser_leg(side, 2.13)
		mesher._add_shoe(side)


func _add_seat() -> void:
	var rings: Array[SkinBuilder.Ring] = []
	for level: float in [0.48, 0.36, 0.24, 0.13, 0.03, -0.05, -0.12, -0.17] as Array[float]:
		var ring: SkinBuilder.Ring = _body.trunk_ring(level, 0.005, 0.0)
		ring.lobes = 0.0
		# Zwischen den Beinen wird der Rumpf schmal und rund.
		ring.width *= 1.0 - 0.16 * smoothstep(0.0, -0.17, level)
		ring.fold = 0.5
		rings.append(ring)
	_skin.tube(rings, _SEGMENTS + 8, _matter, _shape.bottom_color, SkinBuilder.Part.LEG, 2)


## Halbmesser des Hosenbeins: folgt dem Bein oder fällt gerade herab.
func _trouser_ease(share: float) -> float:
	var straight: float = lerpf(0.029, 0.044, _shape.fit) * _h
	var slim: float = _body.leg(minf(share, 2.0)).x
	var hang: float = smoothstep(0.35, 1.0, share)
	return maxf(0.006 + 0.004 * _shape.fit, (straight - slim) * hang)


func _add_trouser_leg(side: int, end: float) -> void:
	var rings: Array[SkinBuilder.Ring] = []
	for share: float in [
		-0.14, -0.04, 0.06, 0.16, 0.27, 0.4, 0.54, 0.67, 0.78, 0.86, 0.93, 1.0, 1.07, 1.15, 1.25, 1.38, 1.52,
		1.65, 1.77, 1.86, 1.94, 2.01, 2.07, 2.13,
	] as Array[float]:
		if share > end + 0.001:
			break
		var ring: SkinBuilder.Ring = _body.leg_ring(side, share, _trouser_ease(share))
		var near_knee: float = exp(-pow((share - 1.0) / 0.22, 2.0))
		var near_shoe: float = smoothstep(1.6, 2.0, share)
		ring.with_folds(0.0025 + 0.003 * near_knee + 0.006 * near_shoe, 0.35 + 0.4 * near_knee + 0.5 * near_shoe)
		if share < 0.1:
			ring.width *= lerpf(0.86, 1.0, smoothstep(-0.14, 0.1, share))
		# Über dem Spann liegt der Saum weiter vorn auf.
		ring.ahead += 0.012 * smoothstep(1.85, 2.1, share)
		rings.append(ring)
	TopMesher._fold_in(rings, 0.005)
	_skin.tube(rings, _SEGMENTS, _matter, _shape.bottom_color, SkinBuilder.Part.LEG)


func _add_skirt() -> void:
	var rings: Array[SkinBuilder.Ring] = []
	var level: float = 0.46
	var end: float = lerpf(-0.62, -1.05, _shape.fit)
	while level > end:
		rings.append(_skirt_ring(level))
		level -= 0.1
	rings.append(_skirt_ring(end))
	TopMesher._fold_in(rings, 0.006)
	_skin.tube(rings, _SEGMENTS + 12, _matter, _shape.bottom_color, SkinBuilder.Part.PLAIN)


func _skirt_ring(level: float) -> SkinBuilder.Ring:
	var ring: SkinBuilder.Ring = _body.trunk_ring(maxf(level, -0.03), 0.008, 0.0)
	var drop: float = maxf(-0.03 - level, 0.0)
	ring.lobes = 0.0
	ring.center.y = _body.height_of(level)
	ring.width += drop * 0.02 * _h
	ring.ahead += drop * 0.022 * _h
	ring.behind += drop * 0.012 * _h
	ring.legs = 0.94 * smoothstep(0.12, -0.35, level)
	return ring.with_folds(0.002 + 0.006 * drop, 0.55)


func _add_bare_leg(side: int, from: float, is_bare: bool) -> void:
	var rings: Array[SkinBuilder.Ring] = []
	var share: float = from
	while share < 2.1:
		rings.append(_body.leg_ring(side, share, 0.0).with_folds(0.0, 0.0))
		share += 0.09
	rings[0].shade = 0.4
	rings[1].shade = 0.7
	if is_bare:
		_skin.tube(rings, 16, SkinBuilder.Matter.SKIN, _shape.skin)
		_add_sock(side)
	else:
		_skin.tube(rings, 16, SkinBuilder.Matter.KNIT, Color(0.05, 0.05, 0.055))


func _add_sock(side: int) -> void:
	var rings: Array[SkinBuilder.Ring] = []
	for share: float in [1.78, 1.8, 1.9, 2.0, 2.1] as Array[float]:
		rings.append(_body.leg_ring(side, share, 0.0035 if share > 1.79 else 0.0).with_folds(0.001, 0.2))
	_skin.tube(rings, 16, SkinBuilder.Matter.KNIT, _shape.shoe_color.lerp(Color.WHITE, 0.55), SkinBuilder.Part.RIB)


func _add_shoe(side: int) -> void:
	# Ort von der Ferse zur Spitze, halbe Breite und Höhe als Anteil der Schuhlänge.
	const PROFILE: PackedVector3Array = [
		Vector3(0.0, 0.075, 0.17), Vector3(0.03, 0.112, 0.245), Vector3(0.1, 0.135, 0.29), Vector3(0.2, 0.138, 0.315),
		Vector3(0.3, 0.138, 0.32), Vector3(0.4, 0.143, 0.28), Vector3(0.5, 0.155, 0.225), Vector3(0.6, 0.168, 0.185),
		Vector3(0.7, 0.178, 0.16), Vector3(0.8, 0.176, 0.142), Vector3(0.88, 0.158, 0.128), Vector3(0.95, 0.12, 0.108),
		Vector3(1.0, 0.065, 0.078),
	]
	var length: float = _body.rig.foot
	var out: float = -1.0 if side == 0 else 1.0
	var bone: int = PersonRig.Bone.FOOT_L + side * PersonRig.LEG_BONES
	var ankle: Vector3 = _body.rig.joints[bone]
	var rings: Array[SkinBuilder.Ring] = []
	for step: Vector3 in PROFILE:
		var top: float = step.z * length
		var middle: float = top * 0.42
		# Der große Zeh liegt innen: Die Spitze zieht zur Körpermitte.
		var inward: float = -out * 0.03 * smoothstep(0.55, 1.0, step.x) * length
		var ring: SkinBuilder.Ring = SkinBuilder.ring(
			Vector3(ankle.x + inward, middle, _body.rig.heel - step.x * length), step.y * length, top - middle,
			middle * 1.55, bone
		).lean(Vector3.FORWARD, Vector3.UP)
		ring.power = 2.5
		ring.ground = 0.012 * smoothstep(0.75, 1.0, step.x)
		ring.fold = 0.15
		ring.between(bone + 1, smoothstep(0.62, 0.82, step.x))
		rings.append(ring)
	_skin.origin = Vector3(ankle.x, 0.0, _body.rig.heel)
	_skin.tube(rings, 18, SkinBuilder.Matter.LEATHER, _shape.shoe_color, SkinBuilder.Part.SHOE, 3)
	_skin.origin = Vector3.ZERO
