class_name BodyProfile
extends RefCounted
## Umriss von Rumpf und Gliedern eines Menschen, auf dem Haut und Kleidung aufbauen.

## Höhen am Rumpf: 0 am Hüftgelenk, 1 am Schultergelenk.
const _LEVELS: PackedFloat32Array = [-0.24, -0.1, 0.0, 0.15, 0.35, 0.55, 0.72, 0.86, 0.96, 1.05, 1.13, 1.22]
## Halbe Breite, Tiefe nach vorn und nach hinten als Anteil der Körpergröße.
const _STRAIGHT: PackedVector3Array = [
	Vector3(0.086, 0.047, 0.055), Vector3(0.095, 0.054, 0.069), Vector3(0.098, 0.057, 0.072),
	Vector3(0.093, 0.059, 0.063), Vector3(0.086, 0.06, 0.054), Vector3(0.091, 0.064, 0.057),
	Vector3(0.097, 0.069, 0.063), Vector3(0.1, 0.063, 0.066), Vector3(0.102, 0.053, 0.062),
	Vector3(0.095, 0.042, 0.053), Vector3(0.063, 0.034, 0.045), Vector3(0.036, 0.031, 0.037),
]
const _CURVED: PackedVector3Array = [
	Vector3(0.093, 0.047, 0.06), Vector3(0.105, 0.054, 0.077), Vector3(0.107, 0.057, 0.079),
	Vector3(0.1, 0.057, 0.066), Vector3(0.077, 0.052, 0.049), Vector3(0.081, 0.057, 0.052),
	Vector3(0.086, 0.064, 0.056), Vector3(0.088, 0.059, 0.058), Vector3(0.09, 0.048, 0.054),
	Vector3(0.084, 0.038, 0.047), Vector3(0.056, 0.031, 0.04), Vector3(0.032, 0.028, 0.033),
]

var shape: PersonShape
var rig: PersonRig
## Körpergröße; Maße im Skript sind Anteile davon.
var h: float
var _hip: float
var _span: float


static func create(p_rig: PersonRig) -> BodyProfile:
	var profile: BodyProfile = BodyProfile.new()
	profile.rig = p_rig
	profile.shape = p_rig.shape
	profile.h = p_rig.shape.height
	profile._hip = p_rig.joints[PersonRig.Bone.THIGH_L].y
	profile._span = p_rig.shoulder_height() - profile._hip
	return profile


## Höhe über dem Boden für eine Rumpfhöhe von 0 (Hüftgelenk) bis 1 (Schultergelenk).
func height_of(level: float) -> float:
	return _hip + _span * level


## Halbe Breite, Tiefe nach vorn und nach hinten in Metern, nackt.
func trunk(level: float) -> Vector3:
	var next: int = 1
	while next < _LEVELS.size() - 2 and _LEVELS[next + 1] < level:
		next += 1
	var share: float = clampf(inverse_lerp(_LEVELS[next], _LEVELS[next + 1], level), 0.0, 1.0)
	var result: Vector3 = _cubic(_STRAIGHT, next, share).lerp(_cubic(_CURVED, next, share), shape.curves)
	var build: float = shape.build
	var belly: float = exp(-pow((level - 0.32) / 0.3, 2.0))
	var stout: float = maxf(build, 0.0)
	result.x *= 1.0 + build * (0.045 + 0.09 * belly)
	result.y *= 1.0 + build * 0.05
	result.y += belly * (0.008 * build + 0.032 * stout * stout + (0.006 if shape.age == PersonShape.Age.SENIOR else 0.0))
	result.z *= 1.0 + build * 0.07
	return result * h * _narrowing(level)


## Kinder sind an Hüfte und Schultern gerader gebaut.
func _narrowing(level: float) -> float:
	return 1.0 - shape.childishness() * 0.04 * smoothstep(0.2, 0.0, absf(level - 0.35) - 0.25)


static func _cubic(table: PackedVector3Array, from: int, share: float) -> Vector3:
	return table[from].cubic_interpolate(
		table[from + 1], table[maxi(from - 1, 0)], table[mini(from + 2, table.size() - 1)], share
	)


## Oberweite als Wölbung in Metern.
func bust(level: float) -> float:
	if shape.age == PersonShape.Age.CHILD:
		return 0.0
	var amount: float = shape.curves * (0.02 + 0.006 * shape.build) + 0.003
	return amount * h * exp(-pow((level - 0.72) / 0.12, 2.0))


## Ring der Kleidung um den Rumpf. [param ease_width] ist die Weite des Stoffs in Metern;
## [param hang] 1 lässt ihn unterhalb der Brust gerade fallen.
func trunk_ring(level: float, ease_width: float, hang: float) -> SkinBuilder.Ring:
	var size: Vector3 = trunk(level)
	var lobes: float = bust(level)
	if level < 0.72 and hang > 0.0:
		var top: Vector3 = trunk(0.74)
		var fall: float = hang * smoothstep(0.72, 0.6, level)
		size = Vector3(
			maxf(size.x, lerpf(size.x, top.x * 0.97, fall)),
			maxf(size.y, lerpf(size.y, top.y + bust(0.72) * 0.55, fall)),
			maxf(size.z, lerpf(size.z, top.z * 0.95, fall))
		)
		lobes *= 1.0 - fall * 0.4
	var ring: SkinBuilder.Ring = SkinBuilder.ring(
		Vector3(0.0, height_of(level), _lean(level)), size.x + ease_width, size.y + ease_width,
		size.z + ease_width, PersonRig.Bone.HIPS
	)
	ring.lobes = lobes
	ring.power = lerpf(2.35, 2.05, smoothstep(0.85, 1.15, level))
	bind_trunk(ring, level)
	return ring


## Leichter Schwung der Wirbelsäule, vorn ist negativ.
func _lean(level: float) -> float:
	return (0.004 + 0.007 * smoothstep(0.4, 1.0, level) + 0.006 * smoothstep(0.95, 1.2, level)) * h


## Verteilt einen Ring auf die Knochen der Wirbelsäule und die Schultern.
func bind_trunk(ring: SkinBuilder.Ring, level: float) -> void:
	const SPINE: float = 0.3
	const CHEST: float = 0.58
	if level < SPINE:
		ring.bone = PersonRig.Bone.HIPS
		ring.between(PersonRig.Bone.SPINE, smoothstep(0.1, 0.42, level))
	elif level < CHEST + 0.16:
		ring.bone = PersonRig.Bone.SPINE
		ring.between(PersonRig.Bone.CHEST, smoothstep(0.42, 0.72, level))
		if level < 0.42:
			ring.bone = PersonRig.Bone.HIPS
			ring.between(PersonRig.Bone.SPINE, smoothstep(0.1, 0.42, level))
	else:
		ring.bone = PersonRig.Bone.CHEST
		ring.between(PersonRig.Bone.NECK, smoothstep(1.02, 1.3, level) * 0.5)
		ring.shoulders = 0.55 * smoothstep(0.72, 0.95, level) * smoothstep(1.2, 1.0, level)


## Punkt auf der Oberfläche des Rumpfs; [param angle] 0 ist vorn, positiv nach rechts.
func trunk_point(level: float, angle: float, ease_width: float, hang: float) -> Vector3:
	return trunk_ring(level, ease_width, hang).at(angle)


## Halbmesser des Arms; [param share] läuft von der Schulter (0) über den Ellbogen (1) zum
## Handgelenk (2). x ist quer, y in Blickrichtung.
func arm(share: float) -> Vector2:
	const SIZES: PackedVector2Array = [
		Vector2(0.03, 0.034), Vector2(0.0275, 0.031), Vector2(0.0235, 0.0245), Vector2(0.0235, 0.0265),
		Vector2(0.0135, 0.0175),
	]
	var size: Vector2 = _between(SIZES, share * 2.0)
	var slim: float = lerpf(1.0, 0.86, shape.curves) * (1.0 + 0.13 * shape.build)
	return size * h * slim * lerpf(1.0, 0.94, shape.childishness())


## Halbmesser des Beins von der Hüfte (0) über das Knie (1) zum Knöchel (2).
func leg(share: float) -> Vector2:
	const SIZES: PackedVector2Array = [
		Vector2(0.049, 0.053), Vector2(0.0435, 0.047), Vector2(0.032, 0.034), Vector2(0.031, 0.034),
		Vector2(0.0195, 0.0235),
	]
	var size: Vector2 = _between(SIZES, share * 2.0)
	var fleshy: float = 1.0 + 0.11 * shape.build + 0.05 * shape.curves * (1.0 - share * 0.5)
	return size * h * fleshy


static func _between(sizes: PackedVector2Array, at: float) -> Vector2:
	var from: int = clampi(floori(at), 0, sizes.size() - 2)
	return sizes[from].cubic_interpolate(
		sizes[from + 1], sizes[maxi(from - 1, 0)], sizes[mini(from + 2, sizes.size() - 1)], at - from
	)


## Ring um den Arm; [param share] wie bei [method arm].
func arm_ring(side: int, share: float, ease_width: float) -> SkinBuilder.Ring:
	const BEND: float = 0.17
	var first: int = PersonRig.Bone.UPPER_ARM_L + side * PersonRig.ARM_BONES
	var size: Vector2 = arm(share)
	var from: Vector3 = rig.joints[first + (0 if share < 1.0 else 1)]
	var to: Vector3 = rig.joints[first + (1 if share < 1.0 else 2)]
	var center: Vector3 = from.lerp(to, share if share < 1.0 else share - 1.0)
	# Die Wadenform des Unterarms: Der Muskel sitzt außen und vorn.
	var ring: SkinBuilder.Ring = SkinBuilder.ring(
		center, size.x + ease_width, size.y + ease_width, size.y * 0.94 + ease_width, first
	)
	if share < 1.5:
		return ring.between(first + 1, smoothstep(1.0 - BEND, 1.0 + BEND, share))
	ring.bone = first + 1
	return ring.between(first + 2, smoothstep(1.9, 2.05, share) * 0.6)


## Übergang vom Rumpf in den Arm: ein Bogen über die Schulter.
func shoulder_rings(side: int, ease_width: float) -> Array[SkinBuilder.Ring]:
	# x, y und Neigung des Bogens; Längen als Anteil der Körpergröße.
	const PATH: PackedVector3Array = [
		Vector3(-0.058, -0.013, 6.0), Vector3(-0.034, -0.012, 18.0), Vector3(-0.015, -0.017, 40.0),
		Vector3(-0.004, -0.029, 62.0), Vector3(0.001, -0.046, 80.0),
	]
	const SIZES: PackedVector2Array = [
		Vector2(0.022, 0.03), Vector2(0.027, 0.034), Vector2(0.0315, 0.0365), Vector2(0.033, 0.0375),
		Vector2(0.032, 0.036),
	]
	var out: float = -1.0 if side == 0 else 1.0
	var arm_bone: int = PersonRig.Bone.UPPER_ARM_L + side * PersonRig.ARM_BONES
	var joint: Vector3 = rig.joints[arm_bone]
	var slim: float = lerpf(1.0, 0.88, shape.curves) * (1.0 + 0.1 * shape.build)
	var result: Array[SkinBuilder.Ring] = []
	for index: int in PATH.size():
		var step: Vector3 = PATH[index]
		var turn: float = deg_to_rad(step.z)
		# An der Naht liegt der Ärmel am Rumpf an, erst über der Schulter wird er weiter.
		var loose: float = ease_width * lerpf(0.45, 1.0, index / 4.0)
		var ring: SkinBuilder.Ring = SkinBuilder.ring(
			joint + Vector3(out * step.x, step.y, 0.0) * h, SIZES[index].x * h * slim + loose,
			SIZES[index].y * h * slim + loose, SIZES[index].y * h * slim * 1.04 + loose, arm_bone - 1
		)
		ring.lean(Vector3(out * cos(turn), -sin(turn), 0.0))
		ring.between(arm_bone, smoothstep(-0.2, 4.0, index))
		ring.fold = 0.35
		result.append(ring)
	result[0].bone = PersonRig.Bone.CHEST
	result[0].between(arm_bone - 1, 0.6)
	return result


## Ring um das Bein von der Hüfte (0) über das Knie (1) zum Knöchel (2).
func leg_ring(side: int, share: float, ease_width: float) -> SkinBuilder.Ring:
	const BEND: float = 0.15
	var first: int = PersonRig.Bone.THIGH_L + side * PersonRig.LEG_BONES
	var size: Vector2 = leg(maxf(share, 0.0))
	var from: Vector3 = rig.joints[first + (0 if share < 1.0 else 1)]
	var to: Vector3 = rig.joints[first + (1 if share < 1.0 else 2)]
	var center: Vector3 = from.lerp(to, share if share < 1.0 else share - 1.0)
	# Gesäß und Wade liegen hinter der Knochenachse.
	var calf: float = exp(-pow((share - 1.35) / 0.26, 2.0))
	var seat: float = smoothstep(0.35, 0.0, share)
	center.z += (0.007 * calf + 0.004 * seat) * h
	var ring: SkinBuilder.Ring = SkinBuilder.ring(
		center, size.x + ease_width, size.y + ease_width, size.y + calf * 0.004 * h + ease_width, first
	)
	if share < 0.4:
		ring.bone = PersonRig.Bone.HIPS
		return ring.between(first, smoothstep(-0.16, 0.18, share))
	if share < 1.5:
		return ring.between(first + 1, smoothstep(1.0 - BEND, 1.0 + BEND, share))
	ring.bone = first + 1
	return ring.between(first + 2, smoothstep(1.85, 2.05, share) * 0.6)


func neck_radius() -> float:
	return lerpf(0.0335, 0.0305, shape.curves) * h * (1.0 + 0.1 * shape.build)


## Mitte des Halses in einer Höhe über dem Boden; er neigt sich nach vorn.
func neck_at(height: float) -> Vector3:
	var top: Vector3 = rig.head_center() + Vector3(0.0, -0.3, 0.085) * rig.head_size
	var foot: Vector3 = Vector3(0.0, rig.shoulder_height(), 0.02 * h)
	return foot.lerp(top, clampf(inverse_lerp(foot.y, top.y, height), -0.3, 1.0)) * Vector3(1.0, 0.0, 1.0) + Vector3(0.0, height, 0.0)
