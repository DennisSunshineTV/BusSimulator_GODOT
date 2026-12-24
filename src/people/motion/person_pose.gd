class_name PersonPose
extends RefCounted
## Haltung eines Menschen. Rumpf und Kopf werden gedreht, Hände und Füße auf Ziele gesetzt; Knie
## und Ellbogen ergeben sich daraus.

const _BONES: int = 25

var rig: PersonRig
## Lage des Hüftknochens über dem Boden.
var hips: Vector3
## Drehung jedes Knochens gegenüber seinem Elternknochen.
var turns: Array[Quaternion] = []
var _world: Array[Quaternion] = []
var _at: PackedVector3Array = []


static func create(p_rig: PersonRig) -> PersonPose:
	var pose: PersonPose = PersonPose.new()
	pose.rig = p_rig
	pose.turns.resize(_BONES)
	pose._world.resize(_BONES)
	pose._at.resize(_BONES)
	pose.turns.fill(Quaternion.IDENTITY)
	pose._world.fill(Quaternion.IDENTITY)
	return pose


## Drehung in Grad: nach vorn beugen, nach links drehen, nach rechts neigen.
static func turned(ahead: float, left: float = 0.0, right: float = 0.0) -> Quaternion:
	return Quaternion.from_euler(Vector3(deg_to_rad(-ahead), deg_to_rad(left), deg_to_rad(-right)))


## Setzt Rumpf und Kopf; danach folgen Arme und Beine.
func set_trunk(
	at: Vector3, pelvis: Quaternion, spine: Quaternion, chest: Quaternion, neck: Quaternion, head: Quaternion
) -> void:
	hips = at
	var list: Array[Quaternion] = [pelvis, spine, chest, neck, head]
	for bone: int in 5:
		turns[bone] = list[bone]
		_follow(bone)
	for side: int in 2:
		lift_shoulder(side, 0.0)


## Hebt eine Schulter um einen Winkel in Grad.
func lift_shoulder(side: int, degrees: float) -> void:
	var bone: int = PersonRig.Bone.SHOULDER_L + side * PersonRig.ARM_BONES
	turns[bone] = turned(0.0, 0.0, degrees if side == 0 else -degrees)
	_follow(bone)


func _follow(bone: int) -> void:
	var parent: int = PersonRig.PARENTS[bone]
	if parent < 0:
		_world[bone] = turns[bone]
		_at[bone] = hips
	else:
		_world[bone] = _world[parent] * turns[bone]
		_at[bone] = _at[parent] + _world[parent] * rig.offset_of(bone)


## Stellt einen Fuß ab. [param ankle] ist die Lage des Knöchels, [param foot] die Drehung der Sohle
## im Raum, [param toes] die Beugung der Zehen und [param open] die Auswärtsdrehung des Knies in Grad.
func set_leg(side: int, ankle: Vector3, foot: Quaternion, toes: float = 0.0, open: float = 6.0) -> void:
	var first: int = PersonRig.Bone.THIGH_L + side * PersonRig.LEG_BONES
	_follow(first)
	var out: float = -1.0 if side == 0 else 1.0
	var pole: Vector3 = _world[PersonRig.Bone.HIPS] * Vector3(out * sin(deg_to_rad(open)), 0.0, -cos(deg_to_rad(open)))
	_bend(first, ankle, rig.thigh, rig.shin, pole, 1.0)
	turns[first + 2] = _world[first + 1].inverse() * foot
	turns[first + 3] = turned(-toes)


## Führt eine Hand zu einem Ziel. [param elbow] dreht den Ellbogen von hinten nach außen (Grad),
## [param roll] die Handfläche nach oben (positiv) oder unten, [param grip] schließt die Finger.
func set_arm(side: int, wrist: Vector3, elbow: float, roll: float, grip: float, flex: float = 0.0) -> void:
	var first: int = PersonRig.Bone.UPPER_ARM_L + side * PersonRig.ARM_BONES
	_follow(first)
	var out: float = -1.0 if side == 0 else 1.0
	var around: float = deg_to_rad(elbow)
	# Bei erhobener Hand hängt der Ellbogen darunter.
	var raised: float = smoothstep(-0.12, 0.12, wrist.y - _at[first].y)
	var pole: Vector3 = _world[PersonRig.Bone.CHEST] * Vector3(
		out * sin(around), lerpf(-0.45, -2.2, raised), cos(around) * (1.0 - raised * 0.7)
	)
	_bend(first, wrist, rig.upper_arm, rig.forearm, pole, -1.0)
	# Die Drehung der Hand verteilt sich auf Unterarm und Handgelenk.
	var twist: float = deg_to_rad(roll) * (1.0 if side == 0 else -1.0)
	turns[first + 1] *= Quaternion(Vector3.UP, twist * 0.55)
	turns[first + 2] = Quaternion(Vector3.UP, twist * 0.45) * turned(-flex)
	var curl: float = grip * (1.0 if side == 0 else -1.0)
	turns[first + 3] = Quaternion(Vector3.BACK, curl * 1.05)
	turns[first + 4] = Quaternion(Vector3.BACK, curl * 1.25)


## Zwei Knochen von einem Gelenk zu einem Ziel; [param pole] zeigt, wohin das Mittelgelenk ausweicht.
func _bend(first: int, target: Vector3, upper: float, lower: float, pole: Vector3, hinge_sign: float) -> void:
	var root: Vector3 = _at[first]
	var span: Vector3 = target - root
	var reach: float = clampf(span.length(), absf(upper - lower) + 0.01, (upper + lower) * 0.9995)
	var ahead: Vector3 = span.normalized()
	pole = (pole - ahead * pole.dot(ahead)).normalized()
	var along: float = (upper * upper + reach * reach - lower * lower) / (2.0 * reach)
	var aside: float = sqrt(maxf(upper * upper - along * along, 0.0))
	var middle: Vector3 = root + ahead * along + pole * aside
	var end: Vector3 = root + ahead * reach
	var hinge: Vector3 = ahead.cross(pole).normalized() * hinge_sign
	_world[first] = _frame(hinge, root - middle)
	_world[first + 1] = _frame(hinge, middle - end)
	turns[first] = _world[PersonRig.PARENTS[first]].inverse() * _world[first]
	turns[first + 1] = _world[first].inverse() * _world[first + 1]


static func _frame(hinge: Vector3, up: Vector3) -> Quaternion:
	var y: Vector3 = up.normalized()
	return Basis(hinge, y, hinge.cross(y)).orthonormalized().get_rotation_quaternion()


## Lage eines Gelenks von Rumpf oder Kopf nach [method set_trunk].
func joint(bone: PersonRig.Bone) -> Vector3:
	return _at[bone]


func world_turn(bone: PersonRig.Bone) -> Quaternion:
	return _world[bone]
