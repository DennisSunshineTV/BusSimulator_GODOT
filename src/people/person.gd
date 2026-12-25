class_name Person
extends Node3D
## Sichtbarer Mensch. Andere Klassen bewegen ihn und wählen seine Bewegungen; der Ursprung
## liegt zwischen den Füßen, Blick nach -Z.

## Bis zu diesen Entfernungen läuft die Bewegung in jedem Bild oder gut zwanzigmal je Sekunde.
const _NEAR: float = 14.0
const _MIDDLE: float = 45.0
const _MIDDLE_STEP: float = 0.045
const _FAR_STEP: float = 0.14
const _HIDDEN_STEP: float = 0.4
const _SHADOW_REACH: float = 55.0
const _VISIBLE_REACH: float = 260.0

var model: PersonModel
## Im Bus: kein Regen auf der Kleidung, Innenlicht statt Straßenlaternen.
var is_inside: bool = false:
	set(value):
		is_inside = value
		for part: MeshInstance3D in _parts:
			part.layers = RenderLayers.INTERIOR if value else RenderLayers.WORLD
			part.set_instance_shader_parameter(&"sheltered", 1.0 if value else 0.0)
## Schritt zur Seite in Metern, quer zum Bezugssystem und unabhängig vom eigentlichen Weg.
var sidestep: float = 0.0:
	set(value):
		if value != sidestep or value != 0.0:
			sidestep = value
			_skeleton.position = basis.inverse() * Vector3(value, 0.0, 0.0)
## Neigung des Oberkörpers gegen Fahrbewegungen in Grad: nach vorn und nach rechts.
var lean: Vector2 = Vector2.ZERO
var clip: StringName = &""

var _skeleton: Skeleton3D
var _player: AnimationPlayer = AnimationPlayer.new()
var _parts: Array[MeshInstance3D] = []
var _pack: MeshInstance3D
var _lap: MeshInstance3D
var _phone: Node3D
var _owed: float = 0.0


static func create(p_model: PersonModel) -> Person:
	var person: Person = Person.new()
	person.model = p_model
	person.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	person._skeleton = p_model.rig.create_skeleton()
	person._skeleton.name = PersonClips.SKELETON
	person.add_child(person._skeleton)
	person._add_part(p_model.mesh)
	if p_model.pack != null:
		person._pack = person._add_part(p_model.pack)
		person._lap = person._add_part(p_model.lap)
		person._lap.visible = false
	if p_model.clips.habit == PersonClips.Habit.PHONE:
		person._add_phone()
	person._player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	person._player.add_animation_library(&"", p_model.clips.library)
	person.add_child(person._player)
	person.play(PersonClips.IDLE, 0.0)
	return person


func _add_part(mesh: ArrayMesh) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	part.skin = model.skin
	part.skeleton = NodePath("..")
	part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	part.visibility_range_end = _VISIBLE_REACH
	_skeleton.add_child(part)
	_parts.append(part)
	return part


## Das Telefon liegt in der rechten Handfläche.
func _add_phone() -> void:
	var hand: BoneAttachment3D = BoneAttachment3D.new()
	hand.bone_name = PersonRig.Bone.find_key(PersonRig.Bone.HAND_R)
	_skeleton.add_child(hand)
	var phone: MeshInstance3D = MeshInstance3D.new()
	phone.mesh = PhoneMesher.shared()
	phone.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	phone.visibility_range_end = 40.0
	phone.transform = Transform3D(
		Basis(Vector3.RIGHT, 0.35), Vector3(-0.03, -model.rig.hand * 0.6, -0.006)
	)
	hand.add_child(phone)
	_phone = phone
	_parts.append(phone)


## Wechselt weich zu einer anderen Bewegung. Schleifen beginnen an einer zufälligen Stelle.
func play(next: StringName, blend: float = 0.3, speed: float = 1.0) -> void:
	_player.speed_scale = speed
	if clip == next and _player.is_playing():
		return
	clip = next
	_player.play(next, blend)
	var is_resting: bool = next in [PersonClips.IDLE, PersonClips.SIT, PersonClips.HOLD]
	if is_resting:
		_player.seek(randf() * _player.current_animation_length)
	if _phone != null:
		_phone.visible = next in [PersonClips.IDLE, PersonClips.SIT]
	if next == PersonClips.SIT and _pack != null:
		_show_pack(true)
	elif next in [PersonClips.WALK, PersonClips.SHUFFLE, PersonClips.IDLE, PersonClips.HOLD] and _pack != null:
		_show_pack(false)


func _show_pack(is_on_lap: bool) -> void:
	_pack.visible = not is_on_lap
	_lap.visible = is_on_lap


## Ob eine einmalige Bewegung zu Ende ist.
func is_done() -> bool:
	return not _player.is_playing()


## Schreibt die Bewegung fort; weit entfernte und verdeckte Menschen seltener.
func animate(delta: float, distance: float, is_seen: bool) -> void:
	_owed += delta
	var step: float = 0.0 if distance < _NEAR else _MIDDLE_STEP if distance < _MIDDLE else _FAR_STEP
	if not is_seen:
		step = maxf(step, _HIDDEN_STEP if distance > 4.0 else _FAR_STEP)
	if _owed < step:
		return
	_player.advance(_owed)
	_owed = 0.0
	if not lean.is_zero_approx():
		var spine: Quaternion = _skeleton.get_bone_pose_rotation(PersonRig.Bone.SPINE)
		_skeleton.set_bone_pose_rotation(PersonRig.Bone.SPINE, PersonPose.turned(lean.x, 0.0, lean.y) * spine)
	if _pack != null and clip in [PersonClips.SIT_DOWN, PersonClips.STAND_UP]:
		var share: float = _player.current_animation_position / maxf(_player.current_animation_length, 0.01)
		_show_pack(share > 0.55 if clip == PersonClips.SIT_DOWN else share < 0.45)
	var casts: GeometryInstance3D.ShadowCastingSetting = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON if distance < _SHADOW_REACH
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	if _parts[0].cast_shadow != casts:
		for part: MeshInstance3D in _parts:
			part.cast_shadow = casts
