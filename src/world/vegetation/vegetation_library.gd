class_name VegetationLibrary
extends RefCounted
## Meshes, Fernbilder und Materialien aller Pflanzen.
##
## Jedes Exemplar ([method TreeSpecies.kind_of]) gibt es in drei Stufen: mit jedem Zweig, mit
## zusammengefassten Zweigen und als Bild. Die Shader blenden je Baum zwischen ihnen über.

const _FOLIAGE_SHADER: Shader = preload("res://src/world/vegetation/foliage.gdshader")
const _BARK_SHADER: Shader = preload("res://src/world/vegetation/bark.gdshader")
const _IMAGE_SHADER: Shader = preload("res://src/world/vegetation/tree_image.gdshader")
const _CANOPY_SHADER: Shader = preload("res://src/world/vegetation/canopy.gdshader")
## Bei Änderungen an der Aufnahme der Fernbilder erhöhen.
const _IMAGE_VERSION: int = 3
## Entfernungen in Metern, in denen die Stufen wechseln, bei Detailfaktor 1.
const _FULL_RANGE: float = 46.0
const _REDUCED_RANGE: float = 135.0
## Bis hierher werfen die vereinfachten Bäume Schatten, dahinter die Bilder.
const _SHADOW_RANGE: float = 60.0
## Größter Detailfaktor aller Grafikprofile; danach richten sich die Ladeentfernungen.
const MAX_DETAIL: float = 1.5
## Breite des Übergangs zwischen zwei Stufen.
const FADE: float = 10.0
const _FOREVER: float = 1.0e6

static var _shared: VegetationLibrary

## Gemeinsames Bildmesh aller fernen Bäume.
var image_mesh: ArrayMesh
var canopy_material: ShaderMaterial = ShaderMaterial.new()

var _full: Array[ArrayMesh] = []
var _reduced: Array[ArrayMesh] = []
var _materials: Array[Array] = [[], []]
var _image_material: ShaderMaterial = ShaderMaterial.new()
var _detail_factor: float = 1.0


## Setzt fertige Oberflächen ([method MaterialLibrary.build]) voraus. Mehrere Aufrufe
## liefern dieselbe Sammlung.
static func build(tree: SceneTree) -> VegetationLibrary:
	if _shared != null:
		return _shared
	var library: VegetationLibrary = VegetationLibrary.new()
	await library._grow_all(tree)
	await library._create_images(tree)
	library.canopy_material.shader = _CANOPY_SHADER
	library.canopy_material.set_shader_parameter(&"macro_noise", MacroNoise.shared())
	library.set_detail(1.0)
	_shared = library
	return library


func full_mesh(kind: int) -> ArrayMesh:
	return _full[kind]


func reduced_mesh(kind: int) -> ArrayMesh:
	return _reduced[kind]


## Farbbilder der fernen Bäume, eines je Exemplar.
func far_images() -> Array[Image]:
	var texture: Texture2DArray = _image_material.get_shader_parameter(&"images")
	var images: Array[Image] = []
	for layer: int in texture.get_layers():
		images.append(texture.get_layer_data(layer))
	return images


## Entfernung, bis zu der Bäume mit allen Zweigen gezeichnet werden.
func full_range() -> float:
	return _FULL_RANGE * _detail_factor


## Entfernung, ab der nur noch Bilder stehen.
func reduced_range() -> float:
	return _REDUCED_RANGE * _detail_factor


## Größte Entfernung, in der eine Stufe je nach Grafikprofil noch sichtbar sein kann.
static func widest_range(is_full: bool) -> float:
	return (_FULL_RANGE if is_full else _REDUCED_RANGE) * MAX_DETAIL + FADE


## Verschiebt alle Übergänge; größer heißt feinere Bäume in größerer Entfernung.
func set_detail(factor: float) -> void:
	_detail_factor = minf(factor, MAX_DETAIL)
	var shadow_range: float = _SHADOW_RANGE * _detail_factor
	for material: ShaderMaterial in _materials[TreeMeshBuilder.Detail.FULL] as Array[ShaderMaterial]:
		material.set_shader_parameter(&"visible_range", Vector3(-_FOREVER, full_range(), FADE))
	for material: ShaderMaterial in _materials[TreeMeshBuilder.Detail.REDUCED] as Array[ShaderMaterial]:
		material.set_shader_parameter(&"visible_range", Vector3(full_range(), reduced_range(), FADE))
		material.set_shader_parameter(&"shadow_range", Vector3(-_FOREVER, shadow_range, FADE))
	_image_material.set_shader_parameter(
		&"visible_range", Vector3(reduced_range(), _FOREVER, FADE)
	)
	_image_material.set_shader_parameter(&"shadow_range", Vector3(shadow_range, _FOREVER, FADE))


func _grow_all(tree: SceneTree) -> void:
	var count: int = TreeSpecies.kind_count()
	_full.resize(count)
	_reduced.resize(count)
	var open: Array[int] = [count]
	var bark: Array[Array] = []
	var foliage: Array[Array] = []
	for species: TreeSpecies in TreeSpecies.all():
		bark.append([_create_bark(species, 0), _create_bark(species, 1)])
		foliage.append([_create_foliage(species, 0), _create_foliage(species, 1)])
	Jobs.use_all_cores(true)
	for kind: int in count:
		var id: TreeSpecies.Id = TreeSpecies.species_of(kind)
		Jobs.submit(
			_grow.bind(TreeSpecies.of(id), kind % TreeSpecies.VARIANTS, bark[id], foliage[id]),
			func(meshes: Array[ArrayMesh]) -> void:
				_full[kind] = meshes[0]
				_reduced[kind] = meshes[1]
				open[0] -= 1
		)
	while open[0] > 0:
		await tree.process_frame
	Jobs.use_all_cores(false)


static func _grow(
	species: TreeSpecies, variant: int, bark: Array, foliage: Array
) -> Array[ArrayMesh]:
	var skeleton: TreeSkeleton = TreeSkeleton.grow(species, variant)
	var meshes: Array[ArrayMesh] = []
	for detail: int in 2:
		var builder: TreeMeshBuilder = TreeMeshBuilder.create(
			species, skeleton, detail as TreeMeshBuilder.Detail
		)
		var mesh: ArrayMesh = ArrayMesh.new()
		builder.wood.append_to(mesh, bark[detail] as ShaderMaterial, true)
		builder.leaves.append_to(mesh, foliage[detail] as ShaderMaterial, true)
		meshes.append(mesh)
	return meshes


func _create_bark(species: TreeSpecies, detail: int) -> ShaderMaterial:
	var source: BaseMaterial3D = MaterialLibrary.shared().get_material(species.bark)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _BARK_SHADER
	material.set_shader_parameter(&"albedo_map", source.albedo_texture)
	material.set_shader_parameter(&"normal_map", source.normal_texture)
	material.set_shader_parameter(&"orm_map", (source as ORMMaterial3D).orm_texture)
	material.set_shader_parameter(&"macro_noise", MacroNoise.shared())
	_materials[detail].append(material)
	return material


func _create_foliage(species: TreeSpecies, detail: int) -> ShaderMaterial:
	var source: ORMMaterial3D = MaterialLibrary.shared().get_material(species.sprig)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _FOLIAGE_SHADER
	material.set_shader_parameter(&"leaves", source.albedo_texture)
	material.set_shader_parameter(&"leaf_normals", source.normal_texture)
	material.set_shader_parameter(&"leaf_details", source.orm_texture)
	material.set_shader_parameter(&"twigs", _bare_sprig(species).albedo_texture)
	material.set_shader_parameter(&"is_deciduous", species.is_deciduous)
	_materials[detail].append(material)
	return material


static func _bare_sprig(species: TreeSpecies) -> ORMMaterial3D:
	var id: StringName = species.sprig
	if species.is_deciduous:
		id = StringName(id + SurfaceRecipes.BARE)
	return MaterialLibrary.shared().get_material(id)


## Fernbilder aller Exemplare als Texturfeld, möglichst aus dem Zwischenspeicher.
func _create_images(tree: SceneTree) -> void:
	var results: Array[SurfaceImages] = []
	var sizes: PackedFloat32Array = []
	for kind: int in TreeSpecies.kind_count():
		var species: TreeSpecies = TreeSpecies.of(TreeSpecies.species_of(kind))
		var size: float = TreeImageBaker.size_of(_full[kind])
		sizes.append(size if species.is_deciduous else -size)
		results.append(null)
	var fingerprints: PackedStringArray = []
	for kind: int in results.size():
		fingerprints.append(_fingerprint(kind))
	var has_display: bool = DisplayServer.get_name() != "headless"
	if has_display:
		await _run(tree, func() -> void:
			for kind: int in results.size():
				results[kind] = SurfaceCache.read_entry(_image_id(kind), fingerprints[kind])
		)
	var raw: Dictionary[int, Array] = {}
	for kind: int in results.size():
		if results[kind] == null and has_display:
			raw[kind] = await TreeImageBaker.bake(_subject(kind, absf(sizes[kind])), tree)
	await _run(tree, func() -> void:
		var workshop: TextureForge = TextureForge.open() if not raw.is_empty() else null
		for kind: int in results.size():
			if results[kind] == null:
				var layers: Array[Image] = []
				if raw.has(kind):
					layers.assign(raw[kind])
				results[kind] = SurfaceImages.from_cutout(layers, workshop)
				if workshop != null:
					SurfaceCache.write_entry(_image_id(kind), fingerprints[kind], results[kind])
		if workshop != null:
			workshop.close()
	)
	_image_material.shader = _IMAGE_SHADER
	_image_material.set_shader_parameter(&"image_sizes", sizes)
	const SLOTS: Array[StringName] = [&"images", &"image_normals"]
	for index: int in SLOTS.size():
		var list: Array[Image] = []
		for images: SurfaceImages in results:
			list.append(images.maps()[index])
		var texture: Texture2DArray = Texture2DArray.new()
		texture.create_from_images(list)
		_image_material.set_shader_parameter(SLOTS[index], texture)
	image_mesh = _create_image_mesh()


static func _run(tree: SceneTree, work: Callable) -> void:
	var is_done: Array[bool] = [false]
	Jobs.submit(work, func(_result: Variant) -> void: is_done[0] = true)
	while not is_done[0]:
		await tree.process_frame


static func _image_id(kind: int) -> StringName:
	var species: String = TreeSpecies.Id.find_key(TreeSpecies.species_of(kind))
	return StringName("tree_%s_%d" % [species.to_lower(), kind % TreeSpecies.VARIANTS])


## Ändert sich mit Wuchs, Zweig oder Rinde des Exemplars.
func _fingerprint(kind: int) -> String:
	var species: TreeSpecies = TreeSpecies.of(TreeSpecies.species_of(kind))
	var shapes: PackedInt64Array = []
	for surface: int in _full[kind].get_surface_count():
		var vertices: PackedVector3Array = _full[kind].surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		shapes.append(hash(vertices.to_byte_array()))
	var library: MaterialLibrary = MaterialLibrary.shared()
	return var_to_str([
		_IMAGE_VERSION, shapes, library.fingerprint_of(species.sprig),
		library.fingerprint_of(species.bark)
	])


func _subject(kind: int, size: float) -> TreeImageBaker.Subject:
	var species: TreeSpecies = TreeSpecies.of(TreeSpecies.species_of(kind))
	var subject: TreeImageBaker.Subject = TreeImageBaker.Subject.new()
	subject.mesh = _full[kind]
	subject.size = size
	subject.bark = MaterialLibrary.shared().get_material(species.bark)
	subject.leaves = MaterialLibrary.shared().get_material(species.sprig)
	subject.twigs = _bare_sprig(species)
	return subject


## Einheitsrechteck; Größe und Ausrichtung bestimmt der Shader.
func _create_image_mesh() -> ArrayMesh:
	var builder: SurfaceBuilder = SurfaceBuilder.new()
	for corner: Vector2 in [
		Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)
	] as Array[Vector2]:
		builder.add_vertex(
			Vector3(corner.x - 0.5, corner.y, 0.0), Vector3.BACK, Vector2(corner.x, 1.0 - corner.y)
		)
	builder.add_triangle(0, 1, 2)
	builder.add_triangle(0, 2, 3)
	var mesh: ArrayMesh = ArrayMesh.new()
	builder.append_to(mesh, _image_material)
	mesh.custom_aabb = AABB(Vector3(-7.0, -1.0, -7.0), Vector3(14.0, 25.0, 14.0))
	return mesh
