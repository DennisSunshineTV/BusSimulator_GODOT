class_name VegetationLibrary
extends RefCounted
## Meshes, Fernbilder und Materialien aller Pflanzen.
##
## Jedes Exemplar ([method TreeSpecies.kind_of]) gibt es in drei Stufen: mit jedem Zweig, mit
## zusammengefassten Zweigen und als Bild. Die Shader blenden je Baum zwischen ihnen über.
## Die mittlere Stufe steht als [PartAtlas] bereit, damit ein Waldstück wenige Zeichenaufrufe braucht.

## Die Übergänge zwischen den Stufen haben sich verschoben.
signal detail_changed

const _FOLIAGE_SHADER: Shader = preload("res://src/world/vegetation/foliage.gdshader")
const _BARK_SHADER: Shader = preload("res://src/world/vegetation/bark.gdshader")
const _IMAGE_SHADER: Shader = preload("res://src/world/vegetation/tree_image.gdshader")
const _CANOPY_SHADER: Shader = preload("res://src/world/vegetation/canopy.gdshader")
## Bei Änderungen an der Aufnahme der Fernbilder erhöhen.
const _IMAGE_VERSION: int = 3
## Entfernungen in Metern, in denen die Stufen wechseln, bei Detailfaktor 1.
const _FULL_RANGE: float = 46.0
const _REDUCED_RANGE: float = 135.0
## Dasselbe für Schatten und Spiegel, denen die Bilder schon früher genügen.
const _PLAIN_RANGE: float = 60.0
## Größter Detailfaktor aller Grafikprofile; danach richten sich die Ladeentfernungen.
const MAX_DETAIL: float = 1.5
## Breite des Übergangs zwischen zwei Stufen.
const FADE: float = 10.0
const _FOREVER: float = 1.0e6
## Dreiecke je Splitter der vereinfachten Bäume.
const _REDUCED_SPLINTER: int = 128
## Rinden in der Reihenfolge ihrer Texturebenen.
const _BARKS: Array[StringName] = [
	SurfaceRecipes.BARK_OAK, SurfaceRecipes.BARK_SPRUCE, SurfaceRecipes.BARK_BEECH, SurfaceRecipes.BARK_BIRCH
]

static var _shared: VegetationLibrary

## Gemeinsames Bildmesh aller fernen Bäume.
var image_mesh: ArrayMesh
## Bäume mit zusammengefassten Zweigen; die Nummern der Teile sind die der Exemplare.
var reduced: PartAtlas = PartAtlas.new(_REDUCED_SPLINTER)
var canopy_material: ShaderMaterial = ShaderMaterial.new()

var _full: Array[ArrayMesh] = []
## Prüfsummen der vollen Meshes; ändern sie sich, gelten die gespeicherten Fernbilder nicht mehr.
var _shapes: Array[PackedInt64Array] = []
var _full_materials: Array[ShaderMaterial] = []
var _reduced_materials: Array[ShaderMaterial] = []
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


## Entfernung, ab der auch Schatten und Spiegelbilder nur noch von den Bildern stammen.
func plain_range() -> float:
	return _PLAIN_RANGE * _detail_factor


## Größte Entfernung, in der eine Stufe je nach Grafikprofil noch sichtbar sein kann.
static func widest_range(is_full: bool) -> float:
	return (_FULL_RANGE if is_full else _REDUCED_RANGE) * MAX_DETAIL + FADE


## Verschiebt alle Übergänge; größer heißt feinere Bäume in größerer Entfernung.
func set_detail(factor: float) -> void:
	_detail_factor = minf(factor, MAX_DETAIL)
	for material: ShaderMaterial in _full_materials:
		material.set_shader_parameter(&"visible_range", Vector3(-_FOREVER, full_range(), FADE))
	for material: ShaderMaterial in _reduced_materials:
		material.set_shader_parameter(&"visible_range", Vector3(full_range(), reduced_range(), FADE))
		material.set_shader_parameter(&"mirror_range", Vector3(-_FOREVER, plain_range(), FADE))
		material.set_shader_parameter(&"shadow_range", Vector3(-_FOREVER, plain_range(), FADE))
	_image_material.set_shader_parameter(&"visible_range", Vector3(reduced_range(), _FOREVER, FADE))
	_image_material.set_shader_parameter(&"mirror_range", Vector3(plain_range(), _FOREVER, FADE))
	_image_material.set_shader_parameter(&"shadow_range", Vector3(plain_range(), _FOREVER, FADE))
	detail_changed.emit()


func _grow_all(tree: SceneTree) -> void:
	var count: int = TreeSpecies.kind_count()
	_full.resize(count)
	var plants: Array[Plant] = []
	plants.resize(count)
	var open: Array[int] = [count]
	var bark: Array[ShaderMaterial] = []
	var foliage: Array[ShaderMaterial] = []
	for species: TreeSpecies in TreeSpecies.all():
		bark.append(_create_bark(species))
		foliage.append(_create_foliage(species))
	Jobs.use_all_cores(true)
	for kind: int in count:
		var id: TreeSpecies.Id = TreeSpecies.species_of(kind)
		Jobs.submit(
			_grow.bind(TreeSpecies.of(id), kind % TreeSpecies.VARIANTS, bark[id], foliage[id]),
			func(plant: Plant) -> void:
				_full[kind] = plant.full
				plants[kind] = plant
				open[0] -= 1
		)
	while open[0] > 0:
		await tree.process_frame
	Jobs.use_all_cores(false)
	for plant: Plant in plants:
		_shapes.append(plant.shapes)
	_collect_reduced(plants)


## Ergebnis eines Hintergrundjobs: volles Mesh und die Dreiecke der einfacheren Fassung.
class Plant:
	extends RefCounted
	var full: ArrayMesh = ArrayMesh.new()
	var shapes: PackedInt64Array
	var wood: PackedFloat32Array
	var leaves: PackedFloat32Array
	var bounds: AABB


static func _grow(
	species: TreeSpecies, variant: int, bark: ShaderMaterial, foliage: ShaderMaterial
) -> Plant:
	var skeleton: TreeSkeleton = TreeSkeleton.grow(species, variant)
	var plant: Plant = Plant.new()
	var builder: TreeMeshBuilder = TreeMeshBuilder.create(species, skeleton, TreeMeshBuilder.Detail.FULL)
	builder.wood.append_to(plant.full, bark, true)
	builder.leaves.append_to(plant.full, foliage, true)
	for part: SurfaceBuilder in [builder.wood, builder.leaves] as Array[SurfaceBuilder]:
		if not part.is_empty():
			plant.shapes.append(hash(part.vertices.to_byte_array()))
	var simple: TreeMeshBuilder = TreeMeshBuilder.create(species, skeleton, TreeMeshBuilder.Detail.REDUCED)
	plant.wood = PartCorners.encode(simple.wood, _REDUCED_SPLINTER * 3, true, _BARKS.find(species.bark))
	plant.leaves = PartCorners.encode(simple.leaves, _REDUCED_SPLINTER * 3, true, species.id)
	plant.bounds = simple.wood.bounds().merge(simple.leaves.bounds())
	return plant


func _collect_reduced(plants: Array[Plant]) -> void:
	var library: MaterialLibrary = MaterialLibrary.shared()
	var bark: ShaderMaterial = ShaderMaterial.new()
	bark.shader = _BARK_SHADER
	var foliage: ShaderMaterial = ShaderMaterial.new()
	foliage.shader = _FOLIAGE_SHADER
	for plant: Plant in plants:
		reduced.register(
			[reduced.append(bark, plant.wood), reduced.append(foliage, plant.leaves)], plant.bounds
		)
	reduced.finish()
	bark = reduced.material_for(bark)
	foliage = reduced.material_for(foliage)
	_reduced_materials = [bark, foliage]
	if not library.has_images():
		return
	var barks: Array[Texture2DArray] = library.create_texture_arrays(_BARKS)
	bark.set_shader_parameter(&"albedo_map", barks[0])
	bark.set_shader_parameter(&"normal_map", barks[1])
	bark.set_shader_parameter(&"orm_map", barks[2])
	bark.set_shader_parameter(&"macro_noise", MacroNoise.shared())
	var sprigs: Array[StringName] = []
	var bare: Array[StringName] = []
	var traits: PackedFloat32Array = []
	traits.resize(16)
	for species: TreeSpecies in TreeSpecies.all():
		sprigs.append(species.sprig)
		bare.append(_bare_id(species))
		traits[species.id] = 1.0 if species.is_deciduous else 0.0
	var leafy: Array[Texture2DArray] = library.create_texture_arrays(sprigs)
	foliage.set_shader_parameter(&"leaves", leafy[0])
	foliage.set_shader_parameter(&"leaf_normals", leafy[1])
	foliage.set_shader_parameter(&"leaf_details", leafy[2])
	foliage.set_shader_parameter(&"twigs", library.create_texture_array(bare, MaterialLibrary.Map.ALBEDO))
	foliage.set_shader_parameter(&"deciduous_layers", traits)


func _create_bark(species: TreeSpecies) -> ShaderMaterial:
	var source: BaseMaterial3D = MaterialLibrary.shared().get_material(species.bark)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _BARK_SHADER
	material.set_shader_parameter(&"albedo_map", source.albedo_texture)
	material.set_shader_parameter(&"normal_map", source.normal_texture)
	material.set_shader_parameter(&"orm_map", (source as ORMMaterial3D).orm_texture)
	material.set_shader_parameter(&"macro_noise", MacroNoise.shared())
	_full_materials.append(material)
	return material


func _create_foliage(species: TreeSpecies) -> ShaderMaterial:
	var source: ORMMaterial3D = MaterialLibrary.shared().get_material(species.sprig)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _FOLIAGE_SHADER
	material.set_shader_parameter(&"leaves", source.albedo_texture)
	material.set_shader_parameter(&"leaf_normals", source.normal_texture)
	material.set_shader_parameter(&"leaf_details", source.orm_texture)
	material.set_shader_parameter(&"twigs", _bare_sprig(species).albedo_texture)
	material.set_shader_parameter(&"is_deciduous", species.is_deciduous)
	_full_materials.append(material)
	return material


static func _bare_sprig(species: TreeSpecies) -> ORMMaterial3D:
	return MaterialLibrary.shared().get_material(_bare_id(species))


static func _bare_id(species: TreeSpecies) -> StringName:
	return StringName(species.sprig + SurfaceRecipes.BARE) if species.is_deciduous else species.sprig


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
	var library: MaterialLibrary = MaterialLibrary.shared()
	return var_to_str([
		_IMAGE_VERSION, _shapes[kind], library.fingerprint_of(species.sprig),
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
