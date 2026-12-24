class_name PersonClips
extends RefCounted
## Berechnet die Bewegungen eines Menschen für seine Körpermaße. Für Hintergrundthreads geeignet.

const IDLE: StringName = &"idle"
const WALK: StringName = &"walk"
const SHUFFLE: StringName = &"shuffle"
const PAY: StringName = &"pay"
const HOLD: StringName = &"hold"
const PRESS: StringName = &"press"
const SIT_DOWN: StringName = &"sit_down"
const SIT: StringName = &"sit"
const STAND_UP: StringName = &"stand_up"

## Gewohnheiten beim Warten und Sitzen.
enum Habit { PLAIN, PHONE, POCKETS, LOOKING }

## Oberkante der Sitzpolster über dem Boden.
const SEAT_HEIGHT: float = 0.485
## Griffhöhe über dem Boden, an der sich Stehende festhalten.
const STRAP_HEIGHT: float = 1.67
const POLE_HEIGHT: float = 1.22
## Schlaufe gegenüber den Füßen, waagerecht.
const HOLD_STRAP: Vector3 = Vector3(0.24, 0.0, -0.2)
## Haltewunschknopf gegenüber den Füßen, waagerecht und als Anteil der Körpergröße.
const PRESS_REACH: Vector3 = Vector3(0.15, 0.0, -0.225)
const _KEYS_PER_SECOND: float = 15.0
## Name des Skelettknotens in den Spuren.
const SKELETON: String = "Body"

var habit: Habit
var walk_speed: float
var shuffle_speed: float
var library: AnimationLibrary = AnimationLibrary.new()

var _rig: PersonRig
var _h: float
var _stoop: float
var _glances: PackedVector2Array = []


static func habit_of(shape: PersonShape) -> Habit:
	var draw: int = shape.number % 10
	if shape.age == PersonShape.Age.SENIOR or shape.age == PersonShape.Age.CHILD:
		return Habit.LOOKING if draw < 5 else Habit.PLAIN
	return Habit.PHONE if draw < 5 else Habit.POCKETS if draw < 7 and shape.curves < 0.4 else Habit.PLAIN


static func build(rig: PersonRig) -> PersonClips:
	var clips: PersonClips = PersonClips.new()
	clips._rig = rig
	clips._h = rig.shape.height
	clips._stoop = 9.0 if rig.shape.age == PersonShape.Age.SENIOR else 4.0 if rig.shape.age == PersonShape.Age.TEEN else 1.5
	clips.habit = habit_of(rig.shape)
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = rig.shape.number * 13 + 5
	for _number: int in 5:
		clips._glances.append(Vector2(random.randf_range(-42.0, 42.0), random.randf_range(-5.0, 9.0)))
	var walk: WalkCycle = WalkCycle.create(rig, 1.0)
	var shuffle: WalkCycle = WalkCycle.create(rig, 0.4)
	clips.walk_speed = walk.speed
	clips.shuffle_speed = shuffle.speed
	clips._bake(WALK, walk.seconds, true, walk.shape, 22.0)
	clips._bake(SHUFFLE, shuffle.seconds, true, shuffle.shape, 18.0)
	clips._bake(IDLE, 10.0, true, clips._shape_idle, 6.0)
	clips._bake(PAY, 2.4, false, clips._shape_pay)
	clips._bake(HOLD, 8.0, true, clips._shape_hold, 6.0)
	clips._bake(PRESS, 1.4, false, clips._shape_press)
	clips._bake(SIT_DOWN, 1.5, false, clips._shape_sit_down)
	clips._bake(SIT, 10.0, true, clips._shape_sit, 5.0)
	clips._bake(STAND_UP, 1.4, false, func(pose: PersonPose, time: float) -> void: clips._shape_sit_down(pose, 1.5 - time * 1.5 / 1.4))
	return clips


## Tastet eine Bewegung ab. [param shaper] stellt die Haltung zu einem Zeitpunkt ein.
func _bake(clip: StringName, seconds: float, is_loop: bool, shaper: Callable, rate: float = _KEYS_PER_SECOND) -> void:
	var animation: Animation = Animation.new()
	animation.length = seconds
	animation.loop_mode = Animation.LOOP_LINEAR if is_loop else Animation.LOOP_NONE
	var names: PackedStringArray = PackedStringArray(PersonRig.Bone.keys())
	var place: int = animation.add_track(Animation.TYPE_POSITION_3D)
	animation.track_set_path(place, NodePath("%s:%s" % [SKELETON, names[0]]))
	for bone: int in names.size():
		var track: int = animation.add_track(Animation.TYPE_ROTATION_3D)
		animation.track_set_path(track, NodePath("%s:%s" % [SKELETON, names[bone]]))
		animation.track_set_interpolation_type(track, Animation.INTERPOLATION_LINEAR)
	var pose: PersonPose = PersonPose.create(_rig)
	var last: Array[Quaternion] = []
	var steps: int = maxi(2, roundi(seconds * rate))
	for step: int in steps + 1:
		var time: float = seconds * step / steps
		# Ein Umlauf endet genau dort, wo er begann.
		shaper.call(pose, 0.0 if is_loop and step == steps else time)
		animation.position_track_insert_key(place, time, pose.hips)
		for bone: int in names.size():
			var turn: Quaternion = pose.turns[bone].normalized()
			if step > 0 and turn.dot(last[bone]) < 0.0:
				turn = -turn
			animation.rotation_track_insert_key(place + 1 + bone, time, turn)
			if step == 0:
				last.append(turn)
			else:
				last[bone] = turn
	library.add_animation(clip, animation)


## Weicher Blickwechsel über eine Schleife: Drehung nach links und Neigung nach unten in Grad.
func _glance(share: float) -> Vector2:
	var at: float = share * _glances.size()
	var from: int = floori(at) % _glances.size()
	return _glances[from].lerp(_glances[(from + 1) % _glances.size()], smoothstep(0.72, 1.0, at - floorf(at)))


## Hüfthöhe im Stand.
func _stand() -> float:
	return _rig.joints[PersonRig.Bone.HIPS].y - 0.008 * _h


func _plant(pose: PersonPose, spread: float = 0.058) -> void:
	for side: int in 2:
		var out: float = -1.0 if side == 0 else 1.0
		pose.set_leg(
			side, Vector3(out * spread * _h, _rig.ankle, -0.012 * _h * out), PersonPose.turned(0.0, -9.0 * out), 0.0, 8.0
		)


## Handgelenk bei locker hängendem Arm.
func _hanging(side: int, sway: float = 0.0) -> Vector3:
	var out: float = -1.0 if side == 0 else 1.0
	var shoulder: Vector3 = _rig.joints[PersonRig.Bone.UPPER_ARM_L + side * PersonRig.ARM_BONES]
	return shoulder + Vector3(
		out * (0.03 + 0.012 * maxf(_rig.shape.build, 0.0)) * _h, -(_rig.upper_arm + _rig.forearm) * 0.978, -0.028 * _h + sway
	)


## Oberkörper im Stand: Gewichtsverlagerung, Atem, Blick.
func _stand_trunk(pose: PersonPose, time: float, seconds: float, bowed: float, look: Vector2) -> void:
	var share: float = time / seconds
	var shift: float = sin(share * TAU) * 0.8 + 0.2 * sin(share * TAU * 3.0)
	var breath: float = sin(share * TAU * 3.0)
	var at: Vector3 = Vector3(0.017 * _h * shift, _stand() - 0.003 * _h * absf(shift), 0.004 * _h)
	pose.set_trunk(
		at, PersonPose.turned(1.0, 1.5 * shift, 2.0 * shift), PersonPose.turned(_stoop * 0.4, -1.0 * shift, -1.6 * shift),
		PersonPose.turned(_stoop * 0.6 - 0.7 * breath, look.x * 0.12, -1.2 * shift),
		PersonPose.turned(_stoop * 0.3 + bowed * 0.45 + look.y * 0.3, look.x * 0.3, 0.0),
		PersonPose.turned(bowed * 0.55 - _stoop * 0.9 + look.y * 0.7, look.x * 0.58, 0.0)
	)
	_plant(pose)


func _shape_idle(pose: PersonPose, time: float) -> void:
	const SECONDS: float = 10.0
	var share: float = time / SECONDS
	var sway: float = 0.004 * sin(share * TAU * 2.0)
	match habit:
		Habit.PHONE:
			_stand_trunk(pose, time, SECONDS, 27.0, Vector2(4.0 * sin(share * TAU), 0.0))
			_hold_phone(pose, share)
		Habit.POCKETS:
			_stand_trunk(pose, time, SECONDS, 0.0, _glance(share) * 0.8)
			for side: int in 2:
				var out: float = -1.0 if side == 0 else 1.0
				pose.set_arm(side, pose.hips + Vector3(out * 0.098 * _h, 0.012 * _h, -0.038 * _h), 42.0, -18.0, 0.55)
		_:
			_stand_trunk(pose, time, SECONDS, 0.0, _glance(share) * (1.25 if habit == Habit.LOOKING else 0.8))
			for side: int in 2:
				pose.set_arm(side, _hanging(side, sway), 16.0, 6.0, 0.32)


## Rechte Hand hält das Telefon vor der Brust, die linke tippt oder hängt.
func _hold_phone(pose: PersonPose, share: float, lift: float = 0.0) -> void:
	var chest: Vector3 = pose.joint(PersonRig.Bone.CHEST)
	var place: Vector3 = chest + Vector3(0.028 * _h, 0.005 * _h + lift, -0.185 * _h)
	pose.set_arm(1, place, 24.0, 78.0, 0.5, -8.0)
	if _rig.shape.number % 3 == 0:
		pose.set_arm(0, _hanging(0), 16.0, 6.0, 0.35)
	else:
		var tap: float = 0.004 * _h * sin(share * TAU * 9.0)
		pose.set_arm(0, place + Vector3(-0.052 * _h, -0.012 * _h + tap, 0.0), 24.0, 62.0, 0.42, -6.0)


## Zeigt Fahrkarte oder Telefon am Drucker vor oder bezahlt.
func _shape_pay(pose: PersonPose, time: float) -> void:
	var out: float = smoothstep(0.1, 0.65, time) * smoothstep(2.35, 1.7, time)
	_stand_trunk(pose, 0.0, 10.0, 8.0 * out, Vector2(16.0 * out, 3.0 * out))
	pose.lift_shoulder(1, 5.0 * out)
	var target: Vector3 = Vector3(0.045 * _h, 0.625 * _h, -0.262 * _h)
	target.z -= 0.012 * _h * sin(clampf((time - 0.8) / 0.7, 0.0, 1.0) * PI)
	pose.set_arm(1, _hanging(1).lerp(target, out), 18.0, lerpf(6.0, 25.0, out), lerpf(0.32, 0.55, out))
	pose.set_arm(0, _hanging(0), 16.0, 6.0, 0.32)


## Kleine Menschen greifen zur Stange, große zur Halteschlaufe.
static func holds_strap(shape: PersonShape) -> bool:
	return shape.height > 1.6


## Griffpunkt gegenüber den Füßen, an dem sich ein Stehender festhält.
static func hold_offset(shape: PersonShape) -> Vector3:
	if holds_strap(shape):
		return HOLD_STRAP + Vector3(0.0, STRAP_HEIGHT, 0.0)
	return Vector3(0.2, POLE_HEIGHT, -0.26)


func _shape_hold(pose: PersonPose, time: float) -> void:
	const SECONDS: float = 8.0
	var share: float = time / SECONDS
	_stand_trunk(pose, time, SECONDS, 0.0, _glance(share) * 0.7)
	_plant(pose, 0.078)
	var target: Vector3 = hold_offset(_rig.shape)
	if holds_strap(_rig.shape):
		pose.lift_shoulder(1, 14.0)
		# Das Handgelenk liegt unter dem Griff.
		pose.set_arm(1, target + Vector3(-0.012, -_rig.hand * 0.6, 0.02), 40.0, -70.0, 0.95)
	else:
		pose.set_arm(1, target + Vector3(-_rig.hand * 0.1, 0.0, _rig.hand * 0.55), 40.0, 0.0, 0.9)
	pose.set_arm(0, _hanging(0), 16.0, 6.0, 0.32)


## Drückt den Haltewunschknopf an einer Stange rechts vorn.
func _shape_press(pose: PersonPose, time: float) -> void:
	var out: float = smoothstep(0.05, 0.5, time) * smoothstep(1.35, 0.85, time)
	_stand_trunk(pose, 0.0, 10.0, 0.0, Vector2(-24.0 * out, 6.0 * out))
	pose.lift_shoulder(1, 6.0 * out)
	# Das Handgelenk bleibt um die Handlänge zurück.
	var target: Vector3 = PRESS_REACH * _h + Vector3(0.0, 1.19, _rig.hand * 0.85)
	target.z -= 0.012 * _h * sin(clampf((time - 0.5) / 0.35, 0.0, 1.0) * PI)
	pose.set_arm(1, _hanging(1).lerp(target, out), 26.0, lerpf(6.0, -20.0, out), lerpf(0.32, 0.2, out))
	pose.set_arm(0, _hanging(0), 16.0, 6.0, 0.32)


func _has_pack() -> bool:
	return _rig.shape.bag == PersonShape.Bag.BACKPACK


## Höhe des Hüftknochens im Sitzen.
func _sit_height() -> float:
	return SEAT_HEIGHT + 0.052 * _h


## Abstand der Hüfte hinter den Füßen im Sitzen.
static func seat_reach(rig: PersonRig) -> float:
	var knee: float = maxf(rig.ankle + rig.shin, SEAT_HEIGHT - 0.03)
	var rise: float = SEAT_HEIGHT + 0.04 * rig.shape.height - knee
	return sqrt(maxf(rig.thigh * rig.thigh - rise * rise, 0.01)) * 0.985


func _seated_feet(pose: PersonPose, share: float) -> void:
	# Kinder reichen mit den Füßen nicht bis zum Boden.
	var lift: float = maxf(SEAT_HEIGHT - 0.03 - _rig.shin - _rig.ankle, 0.0) * share
	for side: int in 2:
		var out: float = -1.0 if side == 0 else 1.0
		pose.set_leg(
			side, Vector3(out * lerpf(0.058, 0.066, share) * _h, _rig.ankle + lift, -0.012 * _h * out),
			PersonPose.turned(0.0, -7.0 * out), 0.0, 7.0
		)


func _shape_sit(pose: PersonPose, time: float) -> void:
	const SECONDS: float = 10.0
	var share: float = time / SECONDS
	_seat(pose, 1.0, sin(share * TAU * 3.0), share)


## Sitzhaltung; [param down] läuft vom Stand (0) bis zum Sitzen (1).
func _seat(pose: PersonPose, down: float, breath: float, share: float) -> void:
	var back: float = smoothstep(0.0, 0.8, down)
	var lowered: float = smoothstep(0.15, 1.0, down)
	var lean: float = 30.0 * sin(clampf(down, 0.0, 1.0) * PI)
	var at: Vector3 = Vector3(
		0.0, lerpf(_stand(), _sit_height(), lowered), seat_reach(_rig) * back + 0.004 * _h
	)
	var look: Vector2 = _glance(share) * 0.8
	var bowed: float = 0.0
	if habit == Habit.PHONE:
		look = Vector2(3.0 * sin(share * TAU), 0.0)
		bowed = 30.0
	elif habit == Habit.LOOKING:
		look.x = look.x * 0.5 + 34.0
	look *= down
	bowed *= down
	pose.set_trunk(
		at, PersonPose.turned(lerpf(1.0, -11.0, lowered) + lean * 0.7),
		PersonPose.turned(lerpf(_stoop * 0.4, 5.0 + _stoop * 0.3, lowered) + lean * 0.3),
		PersonPose.turned(lerpf(_stoop * 0.6, 4.0 + _stoop * 0.5, lowered) - 0.8 * breath, look.x * 0.12),
		PersonPose.turned(2.0 + bowed * 0.45 + look.y * 0.3 - lean * 0.3, look.x * 0.3),
		PersonPose.turned(bowed * 0.55 - _stoop * 0.8 + look.y * 0.7 - lean * 0.45, look.x * 0.58)
	)
	_seated_feet(pose, lowered)
	if habit == Habit.PHONE and down >= 1.0:
		_hold_phone(pose, share, -0.02 * _h if _has_pack() else -0.035 * _h)
		return
	for side: int in 2:
		var out: float = -1.0 if side == 0 else 1.0
		# Auf den Oberschenkeln oder auf dem Rucksack, der dort liegt.
		var rest: float = 0.128 if _has_pack() else 0.047
		var lap: Vector3 = Vector3(out * 0.048 * _h, _sit_height() + rest * _h, at.z - 0.165 * _h)
		var from: Vector3 = _hanging(side) + Vector3(0.0, 0.0, at.z * 0.55)
		pose.set_arm(side, from.lerp(lap, smoothstep(0.35, 1.0, down)), lerpf(16.0, 30.0, down), lerpf(6.0, -62.0, down), 0.36)


func _shape_sit_down(pose: PersonPose, time: float) -> void:
	_seat(pose, clampf(time / 1.4, 0.0, 1.0), 0.0, 0.0)
