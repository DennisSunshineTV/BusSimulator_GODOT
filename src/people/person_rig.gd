class_name PersonRig
extends RefCounted
## Skelett eines Menschen. In Ruhelage sind alle Knochen unverdreht, die Arme hängen gerade
## herab und die Handflächen zeigen zum Körper. Blick nach -Z, links ist -X.

enum Bone {
	HIPS, SPINE, CHEST, NECK, HEAD,
	SHOULDER_L, UPPER_ARM_L, FOREARM_L, HAND_L, FINGERS_L, TIPS_L,
	SHOULDER_R, UPPER_ARM_R, FOREARM_R, HAND_R, FINGERS_R, TIPS_R,
	THIGH_L, SHIN_L, FOOT_L, TOES_L,
	THIGH_R, SHIN_R, FOOT_R, TOES_R,
}

const PARENTS: Array[int] = [
	-1, 0, 1, 2, 3, 2, 5, 6, 7, 8, 9, 2, 11, 12, 13, 14, 15, 0, 17, 18, 19, 0, 21, 22, 23,
]
## Knochen je Arm und je Bein; so weit liegt die rechte Seite hinter der linken.
const ARM_BONES: int = 6
const LEG_BONES: int = 4

var shape: PersonShape
## Gelenke in Metern über dem Boden.
var joints: PackedVector3Array = []
var thigh: float
var shin: float
var upper_arm: float
var forearm: float
## Höhe des Knöchels über der Sohle.
var ankle: float
## Länge der Schuhsohle und ihr Teil hinter dem Knöchel.
var foot: float
var heel: float
## Länge der Hand vom Gelenk bis zur Spitze des Mittelfingers.
var hand: float
## Kopfhöhe vom Kinn bis zum Scheitel.
var head_size: float


static func create(p_shape: PersonShape) -> PersonRig:
	var rig: PersonRig = PersonRig.new()
	rig.shape = p_shape
	var h: float = p_shape.height
	var child: float = p_shape.childishness()
	rig.head_size = lerpf(0.129, 0.148, child) * h * lerpf(1.0, 1.75 / h, 0.25 * (1.0 - child))
	rig.ankle = 0.045 * h
	rig.shin = lerpf(0.243, 0.232, child) * h
	rig.thigh = lerpf(0.24, 0.23, child) * h
	rig.upper_arm = 0.17 * h
	rig.forearm = 0.146 * h
	rig.hand = lerpf(0.108, 0.103, p_shape.curves) * h
	rig.foot = lerpf(0.162, 0.156, p_shape.curves) * h
	rig.heel = rig.foot * 0.27
	rig.joints.resize(Bone.size())
	rig._place_trunk(h, child)
	for side: int in 2:
		rig._place_arm(side, h, child)
		rig._place_leg(side, h)
	return rig


func _place_trunk(h: float, child: float) -> void:
	var hip: float = ankle + shin + thigh
	var shoulder: float = shoulder_height()
	joints[Bone.HIPS] = Vector3(0.0, hip + 0.012 * h, 0.0)
	joints[Bone.SPINE] = Vector3(0.0, lerpf(hip, shoulder, 0.3), 0.006 * h)
	joints[Bone.CHEST] = Vector3(0.0, lerpf(hip, shoulder, 0.58), 0.008 * h)
	joints[Bone.NECK] = Vector3(0.0, shoulder + 0.03 * h, lerpf(0.016, 0.012, child) * h)
	joints[Bone.HEAD] = head_center() + Vector3(0.0, -0.2, 0.06) * head_size


func _place_arm(side: int, h: float, child: float) -> void:
	var out: float = -1.0 if side == 0 else 1.0
	var reach: float = lerpf(lerpf(0.106, 0.095, shape.curves), 0.097, child) * h
	var first: int = Bone.SHOULDER_L + side * ARM_BONES
	var top: Vector3 = Vector3(out * reach * (1.0 + 0.05 * shape.build), shoulder_height(), 0.01 * h)
	joints[first] = Vector3(out * 0.022 * h, shoulder_height() + 0.004 * h, 0.0)
	joints[first + 1] = top
	joints[first + 2] = top + Vector3.DOWN * upper_arm
	joints[first + 3] = joints[first + 2] + Vector3.DOWN * forearm
	joints[first + 4] = joints[first + 3] + Vector3.DOWN * hand * 0.52
	joints[first + 5] = joints[first + 4] + Vector3.DOWN * hand * 0.24


func _place_leg(side: int, h: float) -> void:
	var out: float = -1.0 if side == 0 else 1.0
	var first: int = Bone.THIGH_L + side * LEG_BONES
	joints[first] = Vector3(out * lerpf(0.05, 0.053, shape.curves) * h, ankle + shin + thigh, 0.0)
	joints[first + 1] = joints[first] + Vector3.DOWN * thigh
	joints[first + 2] = joints[first + 1] + Vector3.DOWN * shin
	joints[first + 3] = Vector3(joints[first].x, 0.012 * h, -foot * 0.47)


func shoulder_height() -> float:
	return lerpf(0.818, 0.803, shape.childishness()) * shape.height


## Mitte des Kopfs zwischen den Augen und dem Hinterkopf.
func head_center() -> Vector3:
	return Vector3(0.0, shape.height - head_size * 0.5, -0.002 * shape.height)


## Ruhelage eines Knochens relativ zu seinem Elternknochen.
func offset_of(bone: int) -> Vector3:
	return joints[bone] if PARENTS[bone] < 0 else joints[bone] - joints[PARENTS[bone]]


func create_skeleton() -> Skeleton3D:
	var skeleton: Skeleton3D = Skeleton3D.new()
	var names: PackedStringArray = PackedStringArray(Bone.keys())
	for bone: int in Bone.size():
		skeleton.add_bone(names[bone])
		if PARENTS[bone] >= 0:
			skeleton.set_bone_parent(bone, PARENTS[bone])
		skeleton.set_bone_rest(bone, Transform3D(Basis.IDENTITY, offset_of(bone)))
	skeleton.reset_bone_poses()
	return skeleton


func create_skin() -> Skin:
	var skin: Skin = Skin.new()
	for bone: int in Bone.size():
		skin.add_bind(bone, Transform3D(Basis.IDENTITY, -joints[bone]))
	return skin
