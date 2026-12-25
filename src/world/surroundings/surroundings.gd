class_name Surroundings
extends Node3D
## Umland rund um das Spielgebiet: Gelände, Wälder, Straßen und Häuser bis zum Horizont, dazu die
## Lichtpunkte aller fernen Laternen.

const _HOUSE_SHADER: Shader = preload("res://src/world/surroundings/surroundings_house.gdshader")
const _LAMP_SHADER: Shader = preload("res://src/world/surroundings/distant_lamp.gdshader")
## Kleiner als ein paar Bildpunkte: Dahinter zeichnet niemand mehr Häuser.
const _HOUSE_REACH: float = 7000.0
const _ROAD_REACH: float = 5000.0
const _SLATE_TONE: Color = Color(0.27, 0.28, 0.3)
const _FLAT_TONE: Color = Color(0.45, 0.45, 0.46)

var _lamps: MultiMeshInstance3D


## [param town_lamps] sind die Köpfe der Laternen in der Spielwelt.
static func create(
	data: SurroundingsData, materials: WorldMaterials, canopy: Material, town_lamps: PackedVector3Array
) -> Surroundings:
	var result: Surroundings = Surroundings.new()
	result.name = "Umland"
	for mesh: ArrayMesh in data.terrain:
		result._add(mesh, materials.surroundings)
	for mesh: ArrayMesh in data.forests:
		result._add(mesh, canopy)
	for mesh: ArrayMesh in data.roads:
		var road: MeshInstance3D = result._add(mesh, materials.road(WorldTypes.Surface.ASPHALT))
		road.visibility_range_end = _ROAD_REACH
	result._add_houses(data)
	result._add_lamps(town_lamps + data.lamps)
	return result


func _add(mesh: ArrayMesh, material: Material) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	_settle(node)
	return node


func _settle(node: GeometryInstance3D) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)


func _add_houses(data: SurroundingsData) -> void:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _HOUSE_SHADER
	var tones: PackedColorArray = []
	tones.append_array(BuildingStyle.TILES)
	tones.append_array([_SLATE_TONE, _FLAT_TONE])
	material.set_shader_parameter(&"roof_tones", tones)
	var body: ArrayMesh = create_house_mesh()
	body.surface_set_material(0, material)
	for buffer: PackedFloat32Array in data.houses:
		var many: MultiMesh = MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.use_custom_data = true
		many.mesh = body
		many.instance_count = roundi(buffer.size() / float(SurroundingsData.HOUSE_STRIDE))
		many.buffer = buffer
		many.custom_aabb = _extent_of(buffer)
		var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
		node.multimesh = many
		node.visibility_range_end = _HOUSE_REACH
		_settle(node)


static func _extent_of(buffer: PackedFloat32Array) -> AABB:
	const HALF: float = 40.0
	const HIGHEST: float = 60.0
	var box: AABB = AABB(Vector3(buffer[3], buffer[7], buffer[11]), Vector3.ZERO)
	for at: int in range(0, buffer.size(), SurroundingsData.HOUSE_STRIDE):
		box = box.expand(Vector3(buffer[at + 3], buffer[at + 7], buffer[at + 11]))
	box = box.grow(HALF)
	box.size.y += HIGHEST
	return box


## Einheitskörper aus vier Wänden, zwei Giebeln und zwei Dachflächen, siehe
## surroundings_house.gdshader.
static func create_house_mesh() -> ArrayMesh:
	const WALL: Vector2 = Vector2(0.0, 0.0)
	const GABLE: Vector2 = Vector2(0.5, 0.0)
	const ROOF: Vector2 = Vector2(1.0, 0.0)
	var builder: SurfaceBuilder = SurfaceBuilder.new()
	for turn: int in 4:
		var out: Vector3 = Vector3.BACK.rotated(Vector3.UP, turn * PI * 0.5).round()
		var right: Vector3 = Vector3.UP.cross(out)
		var first: int = builder.vertices.size()
		for corner: Vector2 in [
			Vector2(-0.5, 1.0), Vector2(0.5, 1.0), Vector2(0.5, 0.0), Vector2(-0.5, 0.0)
		] as Array[Vector2]:
			builder.add_vertex(out * 0.5 + right * corner.x + Vector3.UP * corner.y, out, WALL)
		builder.add_triangle(first, first + 1, first + 2)
		builder.add_triangle(first, first + 2, first + 3)
	for side: float in [-1.0, 1.0] as Array[float]:
		var out: Vector3 = Vector3(side, 0.0, 0.0)
		var first: int = builder.add_vertex(Vector3(side * 0.5, 1.0, side * 0.5), out, GABLE)
		builder.add_vertex(Vector3(side * 0.5, 2.0, 0.0), out, GABLE)
		builder.add_vertex(Vector3(side * 0.5, 1.0, side * -0.5), out, GABLE)
		builder.add_triangle(first, first + 1, first + 2)
		var slope: Vector3 = Vector3(0.0, 0.7, side * 0.7)
		first = builder.add_vertex(Vector3(side * -0.5, 2.0, 0.0), slope, ROOF)
		builder.add_vertex(Vector3(side * 0.5, 2.0, 0.0), slope, ROOF)
		builder.add_vertex(Vector3(side * 0.5, 1.0, side * 0.5), slope, ROOF)
		builder.add_vertex(Vector3(side * -0.5, 1.0, side * 0.5), slope, ROOF)
		builder.add_triangle(first, first + 1, first + 2)
		builder.add_triangle(first, first + 2, first + 3)
	var mesh: ArrayMesh = ArrayMesh.new()
	builder.append_to(mesh, null)
	return mesh


func _add_lamps(heads: PackedVector3Array) -> void:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _LAMP_SHADER
	var quad: QuadMesh = QuadMesh.new()
	quad.material = material
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = quad
	many.instance_count = heads.size()
	for index: int in heads.size():
		many.set_instance_transform(index, Transform3D(Basis.IDENTITY, heads[index]))
	_lamps = MultiMeshInstance3D.new()
	_lamps.name = "Laternen"
	_lamps.multimesh = many
	_settle(_lamps)


func _process(_delta: float) -> void:
	_lamps.visible = Atmosphere.lamp_level() > 0.0
