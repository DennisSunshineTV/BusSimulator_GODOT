class_name HandMesher
extends RefCounted
## Hände mit fünf leicht gekrümmten Fingern. Finger und Fingerspitzen haben je einen Knochen.

## Je Finger: Lage quer zur Hand, Halbmesser (Anteile der Körpergröße) und Länge (Anteil der Hand).
const _FINGERS: PackedVector3Array = [
	Vector3(-0.0172, 0.0051, 0.44), Vector3(-0.0057, 0.0053, 0.49), Vector3(0.0058, 0.005, 0.455),
	Vector3(0.0164, 0.0043, 0.36),
]
const _KNUCKLES: float = 0.52

var _skin: SkinBuilder
var _body: BodyProfile
var _wrist: Vector3
var _bone: int
## Richtung der Handfläche: 1 nach rechts.
var _palm: float
var _h: float
var _length: float
var _color: Color
var _matter: SkinBuilder.Matter


static func build(skin: SkinBuilder, body: BodyProfile, side: int) -> void:
	var mesher: HandMesher = HandMesher.new()
	mesher._skin = skin
	mesher._body = body
	mesher._bone = PersonRig.Bone.HAND_L + side * PersonRig.ARM_BONES
	mesher._wrist = body.rig.joints[mesher._bone]
	mesher._palm = 1.0 if side == 0 else -1.0
	mesher._length = body.rig.hand
	var glove: float = 1.12 if body.shape.has_gloves else 1.0
	mesher._h = body.h * glove * lerpf(1.0, 0.9, body.shape.curves)
	mesher._color = body.shape.accessory_color if body.shape.has_gloves else body.shape.skin
	mesher._matter = SkinBuilder.Matter.KNIT if body.shape.has_gloves else SkinBuilder.Matter.SKIN
	mesher._add_palm()
	for number: int in _FINGERS.size():
		mesher._add_finger(number)
	mesher._add_thumb()


func _add_palm() -> void:
	# Abstand vom Handgelenk (Anteil der Hand), halbe Dicke, halbe Breite, Versatz quer.
	const RINGS: Array[Vector4] = [
		Vector4(-0.04, 0.0135, 0.0172, 0.0), Vector4(0.06, 0.013, 0.0178, 0.0), Vector4(0.18, 0.0138, 0.0212, -0.0006),
		Vector4(0.32, 0.0133, 0.0236, -0.0008), Vector4(0.44, 0.0118, 0.0242, 0.0), Vector4(0.52, 0.01, 0.0232, 0.0),
		Vector4(0.565, 0.0068, 0.0205, 0.0),
	]
	var wrist: Vector2 = _body.arm(2.0)
	var rings: Array[SkinBuilder.Ring] = []
	for index: int in RINGS.size():
		var at: Vector4 = RINGS[index]
		var place: Vector3 = _wrist + Vector3(_palm * 0.001 * _h, -at.x * _length, at.w * _h)
		var size: Vector2 = Vector2(at.y, at.z) * _h
		if index == 0:
			size = wrist
		var ring: SkinBuilder.Ring = SkinBuilder.ring(place, size.x, size.y, size.y, _bone)
		ring.power = lerpf(2.0, 2.6, smoothstep(0.0, 0.3, at.x))
		ring.between(_bone + 1, smoothstep(0.44, 0.6, at.x) * 0.6)
		if index == 0:
			ring.bone = _bone - 1
			ring.between(_bone, 0.6)
		rings.append(ring.with_folds(0.0, 0.0))
	_skin.tube(rings, 14, _matter, _color, SkinBuilder.Part.HAND, 2)


## Glied für Glied gekrümmter Schlauch entlang der Richtung [param turns].
func _add_finger(number: int) -> void:
	var data: Vector3 = _FINGERS[number]
	var length: float = data.z * _length
	var radius: float = data.y * _h
	var extra_curl: float = 0.09 * number
	var place: Vector3 = _wrist + Vector3(0.0, -(_KNUCKLES - 0.05) * _length, data.x * _h)
	const STOPS: PackedFloat32Array = [-0.11, 0.0, 0.16, 0.36, 0.48, 0.6, 0.76, 0.88, 0.96]
	const WIDTHS: PackedFloat32Array = [1.0, 1.12, 1.0, 0.98, 1.04, 0.94, 0.9, 0.84, 0.6]
	var rings: Array[SkinBuilder.Ring] = []
	for index: int in STOPS.size():
		var at: float = STOPS[index]
		var bend: float = (0.2 + extra_curl) * smoothstep(-0.05, 0.1, at)
		bend += (0.42 + extra_curl) * smoothstep(0.4, 0.58, at) + 0.25 * smoothstep(0.7, 0.82, at)
		var ahead: Vector3 = Vector3(_palm * sin(bend), -cos(bend), 0.0)
		if index > 0:
			place += ahead * (at - STOPS[index - 1]) * length
		var ring: SkinBuilder.Ring = SkinBuilder.ring(
			place, radius * WIDTHS[index] * 0.94, radius * WIDTHS[index], radius * WIDTHS[index], _bone + 1
		).lean(ahead)
		if at < 0.1:
			ring.bone = _bone
			ring.between(_bone + 1, smoothstep(-0.12, 0.12, at))
		else:
			ring.between(_bone + 2, smoothstep(0.36, 0.62, at))
		rings.append(ring.with_folds(0.0, 0.0))
	_skin.origin = Vector3(at_side(), 0.0, 0.0)
	_skin.tube(rings, 8, _matter, _color, SkinBuilder.Part.HAND, 2)
	_skin.origin = Vector3.ZERO


## Der Shader erkennt Fingernägel an der Außenseite.
func at_side() -> float:
	return _wrist.x


func _add_thumb() -> void:
	const STOPS: PackedFloat32Array = [-0.12, 0.05, 0.25, 0.45, 0.58, 0.74, 0.9, 0.98]
	const WIDTHS: PackedFloat32Array = [1.5, 1.5, 1.25, 1.0, 1.05, 0.98, 0.84, 0.58]
	var length: float = 0.52 * _length
	var radius: float = 0.0062 * _h
	var place: Vector3 = _wrist + Vector3(_palm * 0.004 * _h, -0.1 * _length, -0.0125 * _h)
	var rings: Array[SkinBuilder.Ring] = []
	for index: int in STOPS.size():
		var at: float = STOPS[index]
		var bend: float = smoothstep(0.35, 0.75, at)
		var ahead: Vector3 = Vector3(_palm * 0.34, -0.72, -0.62).lerp(
			Vector3(_palm * 0.3, -0.92, -0.22), bend
		).normalized()
		if index > 0:
			place += ahead * (at - STOPS[index - 1]) * length
		var ring: SkinBuilder.Ring = SkinBuilder.ring(
			place, radius * WIDTHS[index], radius * WIDTHS[index], radius * WIDTHS[index], _bone
		).lean(ahead)
		rings.append(ring.with_folds(0.0, 0.0))
	_skin.tube(rings, 9, _matter, _color, SkinBuilder.Part.HAND, 2)
