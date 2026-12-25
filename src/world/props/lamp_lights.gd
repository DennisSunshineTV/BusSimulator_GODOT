class_name LampLights
extends Node3D
## Licht der Straßenlaternen: Ein Vorrat an Scheinwerfern wandert mit der Kamera zu den
## nächsten Laternen. Weiter entfernte sind nur noch an ihrer leuchtenden Scheibe zu sehen.

const _COLOR: Color = Color(1.0, 0.86, 0.68)
const _ASSIGN_SECONDS: float = 0.25
const _MINIMUM_REACH: float = 45.0

## Lichtpunkthöhe, daraus folgen Reichweite und Stärke.
var mounting_height: float = 5.3
## Anteil am Lampenvorrat der Grafikstufe.
var pool_share: float = 1.0
var has_shadows: bool = true

## Lampenköpfe je geladener Kachel.
var _groups: Dictionary[int, PackedVector3Array] = {}
var _lights: Array[SpotLight3D] = []
var _heads: PackedVector3Array = []
var _age: float = INF
var _reach: float = _MINIMUM_REACH


func _ready() -> void:
	name = "Laternen"
	Graphics.profile_changed.connect(_apply_profile)
	_apply_profile(Graphics.profile)


## Meldet Lampenköpfe an; sie verschwinden zusammen mit [param owner_node].
func add_group(owner_node: Node, heads: PackedVector3Array) -> void:
	if heads.is_empty():
		return
	var id: int = owner_node.get_instance_id()
	_groups[id] = heads
	_age = INF
	owner_node.tree_exited.connect(func() -> void:
		_groups.erase(id)
		_age = INF)


func _apply_profile(profile: GraphicsProfile) -> void:
	for light: SpotLight3D in _lights:
		light.queue_free()
	_lights.clear()
	for index: int in ceili(profile.lamp_lights * pool_share):
		var light: SpotLight3D = SpotLight3D.new()
		light.light_color = _COLOR
		light.spot_range = mounting_height * 4.2
		light.spot_angle = 76.0
		light.spot_angle_attenuation = 0.7
		light.spot_attenuation = 0.8
		light.light_specular = 0.6
		light.light_volumetric_fog_energy = 1.4
		light.rotation_degrees.x = -90.0
		light.shadow_enabled = has_shadows and index < profile.lamp_shadows
		light.shadow_caster_mask &= ~RenderLayers.DISTANT_SHADOW
		if not light.shadow_enabled:
			# Sonst schienen sie durch das Dach in die Busse.
			light.light_cull_mask &= ~(RenderLayers.INTERIOR | RenderLayers.CAB)
		light.shadow_bias = 0.06
		light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		light.visible = false
		add_child(light)
		_lights.append(light)
	_heads.clear()
	_age = INF


func _process(delta: float) -> void:
	var level: float = Atmosphere.lamp_level()
	var camera: Camera3D = get_viewport().get_camera_3d()
	if level <= 0.0 or camera == null or _groups.is_empty():
		for light: SpotLight3D in _lights:
			light.visible = false
		return
	var eye: Vector3 = camera.global_position
	_age += delta
	if _age >= _ASSIGN_SECONDS:
		_age = 0.0
		_assign(eye, -camera.global_basis.z)
	for index: int in _lights.size():
		var light: SpotLight3D = _lights[index]
		if index >= _heads.size():
			light.visible = false
			continue
		var share: float = 1.0 - smoothstep(_reach * 0.75, _reach, _rank(_heads[index], eye, -camera.global_basis.z))
		light.light_energy = level * share * mounting_height * 1.15
		light.visible = share > 0.0


## Lampen hinter der Kamera zählen als weiter entfernt.
static func _rank(head: Vector3, eye: Vector3, forward: Vector3) -> float:
	var away: Vector3 = head - eye
	var distance: float = away.length()
	return distance * (1.0 if away.dot(forward) > -12.0 else 2.2)


func _assign(eye: Vector3, forward: Vector3) -> void:
	var ranked: Array[Vector4] = []
	for heads: PackedVector3Array in _groups.values():
		for head: Vector3 in heads:
			var rank: float = _rank(head, eye, forward)
			if rank < 260.0:
				ranked.append(Vector4(rank, head.x, head.y, head.z))
	ranked.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.x < b.x)
	# Die fernste Lampe des Vorrats ist schon dunkel, dadurch springt beim Tausch nichts.
	_reach = 260.0 if ranked.size() <= _lights.size() else maxf(ranked[_lights.size()].x, _MINIMUM_REACH)
	_heads.clear()
	for index: int in mini(ranked.size(), _lights.size()):
		var head: Vector3 = Vector3(ranked[index].y, ranked[index].z, ranked[index].w)
		_heads.append(head)
		_lights[index].global_position = head + Vector3.DOWN * 0.08
