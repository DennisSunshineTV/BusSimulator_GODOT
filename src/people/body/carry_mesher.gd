class_name CarryMesher
extends RefCounted
## Was Menschen bei sich tragen: Rucksack, Umhängetasche, Schal und Kapuze. Der Rucksack ist ein
## eigenes Netz, weil er im Sitzen vom Rücken auf den Schoß wandert.

const _STRAP_WIDTH: float = 0.019

var _skin: SkinBuilder
var _body: BodyProfile
var _shape: PersonShape
var _ease: float
var _hang: float


static func build(skin: SkinBuilder, pack: SkinBuilder, lap: SkinBuilder, body: BodyProfile) -> void:
	var mesher: CarryMesher = CarryMesher.new()
	mesher._skin = skin
	mesher._body = body
	mesher._shape = body.shape
	var cut: TopMesher.Cut = TopMesher.cut_of(body.shape)
	mesher._ease = cut.ease_width + 0.004
	mesher._hang = cut.hang
	match body.shape.bag:
		PersonShape.Bag.BACKPACK:
			mesher._add_backpack(pack, lap)
		PersonShape.Bag.SHOULDER:
			mesher._add_shoulder_bag()
	if body.shape.has_scarf:
		mesher._add_scarf()


## Zurückgeschlagene Kapuze: ein Wulst um den Nacken.
static func add_hood(skin: SkinBuilder, body: BodyProfile, color: Color, matter: SkinBuilder.Matter) -> void:
	const HALF: float = 2.3
	const STEPS: int = 15
	var h: float = body.h
	var rings: Array[SkinBuilder.Ring] = []
	for step: int in STEPS:
		var turn: float = lerpf(-HALF, HALF, step / float(STEPS - 1))
		var back: float = smoothstep(HALF, 0.0, absf(turn))
		# 0 ist hinten; der Weg läuft von links vorn über den Nacken nach rechts vorn.
		var away: Vector3 = Vector3(sin(turn), 0.0, cos(turn))
		var along: Vector3 = Vector3(cos(turn), 0.0, -sin(turn))
		var spread: float = lerpf(0.043, 0.047, back) * h
		var place: Vector3 = body.neck_at(body.height_of(lerpf(1.0, 1.07, back)))
		var ring: SkinBuilder.Ring = SkinBuilder.ring(
			place + away * spread, lerpf(0.01, 0.036, back) * h, lerpf(0.008, 0.02, back) * h,
			lerpf(0.008, 0.012, back) * h, PersonRig.Bone.CHEST
		).lean(along, away)
		ring.center.y -= 0.012 * h * back
		rings.append(ring.with_folds(0.005, 0.8))
	skin.tube(rings, 12, matter, color, SkinBuilder.Part.PLAIN, 3)


func _add_scarf() -> void:
	const STEPS: int = 20
	var h: float = _body.h
	var rings: Array[SkinBuilder.Ring] = []
	for step: int in STEPS + 1:
		var turn: float = TAU * step / STEPS
		var away: Vector3 = Vector3(sin(turn), 0.0, cos(turn))
		var ring: SkinBuilder.Ring = SkinBuilder.ring(
			_body.neck_at(_body.height_of(1.1 + 0.05 * cos(turn))) + away * 0.047 * h, 0.021 * h, 0.017 * h, 0.012 * h,
			PersonRig.Bone.CHEST
		).lean(Vector3(cos(turn), 0.0, -sin(turn)), away)
		rings.append(ring.between(PersonRig.Bone.NECK, 0.4).with_folds(0.006, 1.0))
	_skin.tube(rings, 12, SkinBuilder.Matter.KNIT, _shape.accessory_color, SkinBuilder.Part.RIB)
	var end: Array[SkinBuilder.Ring] = []
	for step: int in 6:
		var level: float = lerpf(1.08, 0.62, step / 5.0)
		var ring: SkinBuilder.Ring = SkinBuilder.ring(
			_body.trunk_point(level, -0.25, _ease + 0.012, _hang), 0.034 * h, 0.006 * h, 0.006 * h, PersonRig.Bone.CHEST
		)
		ring.power = 3.0
		end.append(ring.between(PersonRig.Bone.SPINE, smoothstep(0.8, 0.5, level) * 0.6).with_folds(0.004, 0.8))
	_skin.tube(end, 12, SkinBuilder.Matter.KNIT, _shape.accessory_color, SkinBuilder.Part.RIB, 2)


## Rucksack auf dem Rücken mit Trägern und derselbe Rucksack auf den Oberschenkeln.
func _add_backpack(worn: SkinBuilder, lap: SkinBuilder) -> void:
	var h: float = _body.h
	var is_small: bool = _shape.age == PersonShape.Age.CHILD
	var half: Vector3 = Vector3(0.083 if not is_small else 0.092, 0.13, 0.05) * h
	var back: Vector3 = _body.trunk_point(0.66, PI, _ease, _hang) + Vector3(0.0, 0.0, half.z * 0.94)
	_add_pack(worn, back, half, 1.0)
	# In Ruhelage hängt er vor den Oberschenkeln, im Sitzen liegt er darauf.
	var hip: Vector3 = _body.rig.joints[PersonRig.Bone.THIGH_L]
	_add_pack(lap, Vector3(0.0, hip.y - 0.145 * h, -0.05 * h - half.z), half, -1.0)
	_skin = worn
	for side: float in [-1.0, 1.0] as Array[float]:
		_add_pack_strap(side)


## [param facing] 1 trägt die Außentasche hinten, -1 vorn.
func _add_pack(target: SkinBuilder, center: Vector3, half: Vector3, facing: float) -> void:
	var is_worn: bool = facing > 0.0
	var rings: Array[SkinBuilder.Ring] = []
	for step: int in 11:
		var turn: float = lerpf(-PI * 0.48, PI * 0.48, step / 10.0)
		var size: float = pow(cos(turn), 0.45)
		rings.append(_pack_ring(
			center + Vector3(0.0, -sin(turn) * half.y, 0.0), half.x * size * (1.0 - 0.1 * sin(turn)),
			half.z * size * (1.05 - 0.3 * sin(turn)), half.z * size * 0.8, is_worn
		).with_folds(0.004, 0.6))
	# Oben beginnen: tube läuft vom Kopf weg.
	target.tube(rings, 20, SkinBuilder.Matter.SHELL, _shape.accessory_color, SkinBuilder.Part.SEAMS, 3)
	var pocket: Array[SkinBuilder.Ring] = []
	for step: int in 7:
		var turn: float = lerpf(-PI * 0.47, PI * 0.47, step / 6.0)
		var size: float = pow(cos(turn), 0.4)
		pocket.append(_pack_ring(
			center + Vector3(0.0, -half.y * 0.35 - sin(turn) * half.y * 0.5, half.z * facing), half.x * 0.76 * size,
			half.z * 0.42 * size, half.z * 0.3 * size, is_worn
		).with_folds(0.003, 0.5))
	target.tube(pocket, 16, SkinBuilder.Matter.SHELL, _shape.accessory_color.darkened(0.25), SkinBuilder.Part.SEAMS, 3)


## Querschnitt des Rucksacks; [param outer] ist seine Tiefe vom Körper weg.
static func _pack_ring(center: Vector3, width: float, outer: float, inner: float, is_worn: bool) -> SkinBuilder.Ring:
	var ring: SkinBuilder.Ring = SkinBuilder.ring(
		center, width, inner if is_worn else outer, outer if is_worn else inner,
		PersonRig.Bone.CHEST if is_worn else PersonRig.Bone.THIGH_L
	)
	ring.power = 3.4
	return ring if is_worn else ring.between(PersonRig.Bone.THIGH_R, 0.5)


## Träger vom oberen Rand über die Schulter und unter dem Arm zurück; Höhe und Winkel am Rumpf.
func _add_pack_strap(side: float) -> void:
	var path: PackedVector2Array = [
		Vector2(0.98, 2.68), Vector2(1.08, 2.2), Vector2(1.115, 1.57), Vector2(1.07, 1.0), Vector2(0.93, 0.8),
		Vector2(0.76, 0.86), Vector2(0.6, 1.05), Vector2(0.48, 1.45), Vector2(0.42, 1.95), Vector2(0.4, 2.5),
	]
	for index: int in path.size():
		path[index].y *= side
	_add_strap(path, _STRAP_WIDTH)


func _add_shoulder_bag() -> void:
	var h: float = _body.h
	var side: float = 1.0 if _shape.face % 2 == 0 else -1.0
	var hip: Vector3 = _body.trunk_point(0.06, side * 1.75, _ease + 0.03, _hang)
	var half: Vector3 = Vector3(0.022, 0.055, 0.075) * h
	var rings: Array[SkinBuilder.Ring] = []
	for step: int in 9:
		var turn: float = lerpf(-PI * 0.47, PI * 0.47, step / 8.0)
		var size: float = pow(cos(turn), 0.35)
		var ring: SkinBuilder.Ring = SkinBuilder.ring(
			hip + Vector3(side * half.x * 0.6, -sin(turn) * half.y, 0.0), half.x * size, half.z * size, half.z * size,
			PersonRig.Bone.HIPS
		)
		ring.power = 3.2
		rings.append(ring.with_folds(0.002, 0.3))
	_skin.tube(rings, 18, SkinBuilder.Matter.LEATHER, _shape.accessory_color, SkinBuilder.Part.SEAMS, 3)
	var path: PackedVector2Array = [
		Vector2(0.2, 1.5), Vector2(0.4, 0.95), Vector2(0.62, 0.4), Vector2(0.84, -0.22), Vector2(1.02, -0.8), Vector2(1.115, -1.57),
		Vector2(1.05, -2.35), Vector2(0.86, -2.9), Vector2(0.62, -3.4), Vector2(0.4, -3.95), Vector2(0.2, -4.4),
	]
	for index: int in path.size():
		path[index].y *= side
	_add_strap(path, _STRAP_WIDTH * 0.75)


## Flaches Band auf der Kleidung. [param path] nennt Höhe und Winkel am Rumpf.
func _add_strap(path: PackedVector2Array, width: float) -> void:
	const STEPS: int = 5
	var places: PackedVector3Array = []
	var levels: PackedFloat32Array = []
	for step: int in (path.size() - 1) * STEPS + 1:
		var from: int = mini(floori(step / float(STEPS)), path.size() - 2)
		var at: Vector2 = path[from].cubic_interpolate(
			path[from + 1], path[maxi(from - 1, 0)], path[mini(from + 2, path.size() - 1)], step / float(STEPS) - from
		)
		levels.append(at.x)
		places.append(TopMesher.surface_point(_body, at.x, at.y, 0.006))
	var rings: Array[SkinBuilder.Ring] = []
	for index: int in places.size():
		var place: Vector3 = places[index]
		var ahead: Vector3 = places[mini(index + 1, places.size() - 1)] - places[maxi(index - 1, 0)]
		# Senkrecht zur Oberfläche: vom Rumpf weg, auf der Schulter nach oben.
		var axis: Vector3 = Vector3(0.0, place.y, 0.012 * _body.h)
		var out: Vector3 = (place - axis).normalized()
		out.y = 2.4 * smoothstep(0.92, 1.07, levels[index])
		var ring: SkinBuilder.Ring = SkinBuilder.ring(place, width, 0.0028, 0.003, PersonRig.Bone.CHEST).lean(
			ahead.normalized(), out.normalized()
		)
		ring.power = 3.0
		_body.bind_trunk(ring, levels[index])
		rings.append(ring.with_folds(0.0, 0.0))
	_skin.tube(rings, 8, SkinBuilder.Matter.SHELL, _shape.accessory_color.darkened(0.2))
