class_name Interior
extends Node3D
## Eingerichteter, begehbarer Raum eines Geschäfts.


## Im Hintergrund fertig berechneter Raum.
class Draft:
	extends RefCounted
	var plan: InteriorPlan
	var style: RoomStyle
	var canvas: InteriorCanvas
	var shade: FloorShade


const _DISPLAY_LEVEL: float = 0.92

var plan: InteriorPlan
var style: RoomStyle
var door: RoomDoor
var materials: InteriorMaterials
var people: RoomPeople
## Erst da, wenn die Klänge berechnet sind.
var sounds: RoomSounds

var _lights: Array[DirectionalLight3D] = []


## Für Hintergrundthreads; [code]null[/code] ohne Eingang.
static func draft(building: BuildingData, world: WorldData, index: WorldIndex) -> Draft:
	var result: Draft = Draft.new()
	result.plan = InteriorPlan.create(building, world.local(), index)
	if result.plan == null:
		return null
	result.style = RoomStyle.create(result.plan)
	result.canvas = InteriorCanvas.new()
	result.canvas.random.seed = result.plan.seed_value
	RoomShell.build(result.canvas, result.plan, result.style)
	RoomDoor.add_fixed(result.canvas, result.plan)
	Furnisher.furnish(result.canvas, result.plan, result.style)
	result.shade = FloorShade.create(result.plan, result.canvas)
	return result


static func create(source: Draft, cast: RoomCast) -> Interior:
	var node: Interior = Interior.new()
	node.name = "Interior"
	node.plan = source.plan
	node.style = source.style
	node.transform = source.plan.frame
	node.materials = InteriorMaterials.create(source.plan, source.style, source.shade)
	node._add_mesh(source.canvas.solid, node.materials.surface, true)
	if not source.canvas.glass.is_empty():
		node._add_mesh(source.canvas.glass, node.materials.glass, false)
	for batch: MultiMeshInstance3D in source.canvas.goods.instantiate(node.materials.goods):
		node.add_child(batch)
	for spec: LabelSpec in source.canvas.labels:
		var label: Label3D = spec.instantiate()
		label.shaded = false
		label.visibility_range_end = 40.0
		node.add_child(label)
	node.add_child(RoomCollision.create(source.plan, source.canvas))
	node.door = RoomDoor.create(source.plan, node.materials.surface, node.materials.glass)
	node.add_child(node.door)
	node.people = RoomPeople.create(source.plan, source.style, source.canvas.spots, cast)
	node.add_child(node.people)
	node._add_lights()
	return node


func _add_mesh(builder: SurfaceBuilder, material: Material, has_shadow: bool) -> void:
	var mesh: ArrayMesh = ArrayMesh.new()
	builder.append_to(mesh, material)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if not has_shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## Zwei schattenlose Lichter nur für Menschen; Flächen und Waren rechnen selbst.
func _add_lights() -> void:
	for tilt: Vector3 in [Vector3(-68.0, 25.0, 0.0), Vector3(-20.0, 205.0, 0.0)] as Array[Vector3]:
		var light: DirectionalLight3D = DirectionalLight3D.new()
		light.rotation_degrees = tilt
		light.light_cull_mask = RenderLayers.ROOM
		light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		light.light_specular = 0.3
		light.light_color = Color(1.0, 0.965, 0.92).lerp(Color(1.0, 0.77, 0.52), style.warmth)
		add_child(light)
		_lights.append(light)


func contains(place: Vector3) -> bool:
	return plan.contains(place)


## [param visitor] ist der Ort des Fahrers in der Welt.
func advance(delta: float, visitor: Vector3) -> void:
	door.advance(delta, global_transform.affine_inverse() * visitor)
	people.advance(delta, visitor)
	if sounds != null:
		sounds.advance(delta, people.count())
	elif SoundLibrary.has_all(RoomSounds.SOUNDS):
		sounds = RoomSounds.create(plan, door)
		add_child(sounds)
	var exposure: float = 1.0
	var environment: Environment = get_world_3d().environment
	if environment != null:
		exposure = environment.tonemap_exposure
	var level: float = _DISPLAY_LEVEL * style.brightness / exposure
	materials.set_level(level)
	_lights[0].light_energy = level * 0.85
	_lights[1].light_energy = level * 0.4
	materials.set_people(people.shadows(global_transform.affine_inverse() * visitor))
