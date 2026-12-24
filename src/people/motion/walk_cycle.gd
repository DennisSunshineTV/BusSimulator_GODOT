class_name WalkCycle
extends RefCounted
## Gangzyklus: Fersenauftritt, Abrollen, Abstoß über den Ballen und Schwung. Ein Zyklus sind zwei
## Schritte; der Fuß am Boden bleibt relativ zur Straße stehen.

## Anteil des Zyklus, in dem ein Fuß den Boden berührt.
const _STANCE: float = 0.61

var speed: float
var seconds: float
var _rig: PersonRig
var _h: float
var _vigor: float
var _stoop: float


## [param pace] 1 ist zügiges Gehen, 0,35 das Aufrücken in einer Schlange.
static func create(rig: PersonRig, pace: float) -> WalkCycle:
	var cycle: WalkCycle = WalkCycle.new()
	cycle._rig = rig
	cycle._h = rig.shape.height
	var leg: float = rig.thigh + rig.shin + rig.ankle
	var is_old: bool = rig.shape.age == PersonShape.Age.SENIOR
	cycle._vigor = pace * (0.72 if is_old else 1.0)
	cycle._stoop = 7.0 if is_old else 2.0
	# Bequemes Tempo wächst mit der Wurzel der Beinlänge.
	cycle.speed = 0.42 * sqrt(9.81 * leg) * cycle._vigor
	cycle.seconds = 1.12 * sqrt(leg / 0.94) * lerpf(1.35, 1.0, smoothstep(0.2, 1.0, cycle._vigor))
	return cycle


func shape(pose: PersonPose, time: float) -> void:
	var phase: float = time / seconds
	var stride: float = speed * seconds
	var sway: float = sin((phase - 0.05) * TAU)
	var bounce: float = cos((phase - 0.05) * TAU * 2.0)
	var stand: float = _rig.joints[PersonRig.Bone.HIPS].y
	var drop: float = 0.012 * _h + 0.03 * _vigor * _h * (stride / (1.5 * _h)) * 0.4
	var at: Vector3 = Vector3(-0.011 * _h * sway, stand - drop - 0.009 * _h * _vigor * bounce, 0.0)
	var yaw: float = 5.0 * _vigor * cos(phase * TAU)
	var roll: float = -2.6 * _vigor * sway
	pose.set_trunk(
		at, PersonPose.turned(2.0 + _stoop * 0.3, yaw, roll), PersonPose.turned(_stoop * 0.5, -yaw * 0.8, -roll * 0.6),
		PersonPose.turned(_stoop * 0.5, -yaw * 1.1, -roll * 0.5), PersonPose.turned(2.0, yaw * 0.5, 0.0),
		PersonPose.turned(-_stoop * 0.9 - 1.0 - 0.8 * bounce * _vigor, yaw * 0.4, 0.0)
	)
	for side: int in 2:
		_step(pose, side, fposmod(phase + (0.0 if side == 0 else 0.5), 1.0), stride)
		_swing_arm(pose, side, phase)


func _step(pose: PersonPose, side: int, phase: float, stride: float) -> void:
	var out: float = -1.0 if side == 0 else 1.0
	var x: float = out * 0.034 * _h
	var reach: float = stride * _STANCE * 0.5
	var ball: float = _rig.foot * 0.47
	var toe_out: float = 6.0 * -out
	var pitch: float = 0.0
	var toes: float = 0.0
	var ankle: Vector3 = Vector3(x, _rig.ankle, 0.0)
	if phase < _STANCE:
		var ground: float = -reach + stride * phase
		var landing: float = 1.0 - smoothstep(0.0, 0.11, phase)
		var push: float = smoothstep(0.36, _STANCE, phase)
		pitch = -19.0 * _vigor * landing + 40.0 * minf(_vigor + 0.15, 1.0) * push * push
		if pitch < 0.0:
			# Rollt über die Ferse ab.
			ankle = _pivot(Vector3(x, 0.0, ground + _rig.heel), Vector3(0.0, _rig.ankle, -_rig.heel), pitch)
		else:
			ankle = _pivot(Vector3(x, 0.0, ground - ball), Vector3(0.0, _rig.ankle, ball), pitch)
			toes = pitch
	else:
		var swing: float = (phase - _STANCE) / (1.0 - _STANCE)
		var push_off: float = 40.0 * minf(_vigor + 0.15, 1.0)
		var from: Vector3 = _pivot(Vector3(x, 0.0, reach - ball), Vector3(0.0, _rig.ankle, ball), push_off)
		var to: Vector3 = _pivot(Vector3(x, 0.0, -reach + _rig.heel), Vector3(0.0, _rig.ankle, -_rig.heel), -19.0 * _vigor)
		var share: float = swing * swing * (3.0 - 2.0 * swing)
		ankle = from.lerp(to, share)
		ankle.y += (0.012 + 0.018 * _vigor) * _h * sin(swing * PI)
		pitch = lerpf(push_off, -19.0 * _vigor, smoothstep(0.0, 0.85, swing))
		toes = push_off * smoothstep(0.25, 0.0, swing)
	pose.set_leg(side, ankle, Quaternion(Vector3.UP, deg_to_rad(toe_out)) * PersonPose.turned(pitch), toes, 4.0)


## Lage des Knöchels, wenn der Fuß um einen Punkt am Boden kippt.
static func _pivot(ground: Vector3, arm: Vector3, pitch: float) -> Vector3:
	return ground + PersonPose.turned(pitch) * arm


func _swing_arm(pose: PersonPose, side: int, phase: float) -> void:
	var out: float = -1.0 if side == 0 else 1.0
	# Der Arm schwingt mit dem gegenüberliegenden Bein.
	var swing: float = -cos((phase + (0.0 if side == 0 else 0.5) - 0.04) * TAU)
	var forward: float = 0.5 + 0.5 * swing
	var shoulder: Vector3 = pose.joint(PersonRig.Bone.CHEST) + pose.world_turn(PersonRig.Bone.CHEST) * (
		_rig.joints[PersonRig.Bone.UPPER_ARM_L + side * PersonRig.ARM_BONES] - _rig.joints[PersonRig.Bone.CHEST]
	)
	var angle: float = deg_to_rad(lerpf(-20.0, 24.0, forward) * minf(_vigor + 0.1, 1.0) + 2.0)
	var length: float = (_rig.upper_arm + _rig.forearm) * lerpf(0.985, 0.94, forward)
	var wrist: Vector3 = shoulder + Vector3(out * (0.028 + 0.01 * _rig.shape.build) * _h, -cos(angle) * length, -sin(angle) * length)
	pose.set_arm(side, wrist, 12.0, 8.0, 0.3)
