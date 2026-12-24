class_name VegetationLibrary
extends RefCounted
## Meshes und Materialien aller Pflanzenarten in ihren Detailstufen.

const _FOLIAGE_SHADER: Shader = preload("res://src/world/vegetation/foliage.gdshader")
const _BARK_SHADER: Shader = preload("res://src/world/vegetation/bark.gdshader")
const _FAR_SHADER: Shader = preload("res://src/world/vegetation/foliage_far.gdshader")

static var _shared: VegetationLibrary

## Je Art ein Feld mit drei Meshes ([enum TreeMeshBuilder.Detail]).
var meshes: Array[Array] = []
var canopy_material: ShaderMaterial = ShaderMaterial.new()

var _twigs: ImageTexture


## Rechnet beim ersten Aufruf; läuft in einem Hintergrundauftrag.
static func shared() -> VegetationLibrary:
	return _shared


static func create(noise: Texture2D) -> VegetationLibrary:
	if _shared != null:
		return _shared
	var library: VegetationLibrary = VegetationLibrary.new()
	var textures: Array[ImageTexture] = []
	for leaf: TreeSpecies.Leaf in [
		TreeSpecies.Leaf.BROAD, TreeSpecies.Leaf.SMALL, TreeSpecies.Leaf.NEEDLE
	] as Array[TreeSpecies.Leaf]:
		textures.append(ImageTexture.create_from_image(LeafTexture.create(leaf)))
	library._twigs = ImageTexture.create_from_image(LeafTexture.create_twigs())
	for species: TreeSpecies in TreeSpecies.all():
		library._add_species(species, textures[species.leaf], noise)
	library.canopy_material = _far_material(Color(0.29, 0.37, 0.16), noise)
	library.canopy_material.set_shader_parameter(&"canopy", 1.0)
	library.canopy_material.set_shader_parameter(&"ragged", 0.0)
	_shared = library
	return library


func mesh(species: TreeSpecies.Id, detail: TreeMeshBuilder.Detail) -> ArrayMesh:
	return meshes[species][detail]


func _add_species(species: TreeSpecies, texture: Texture2D, noise: Texture2D) -> void:
	var foliage: ShaderMaterial = ShaderMaterial.new()
	foliage.shader = _FOLIAGE_SHADER
	foliage.set_shader_parameter(&"leaves", texture)
	foliage.set_shader_parameter(&"tint", species.tint)
	foliage.set_shader_parameter(&"texture_size", float(LeafTexture.SIZE))
	foliage.set_shader_parameter(&"twigs", _twigs)
	foliage.set_shader_parameter(&"bark", species.bark)
	var is_deciduous: float = 0.0 if species.leaf == TreeSpecies.Leaf.NEEDLE else 1.0
	foliage.set_shader_parameter(&"deciduous", is_deciduous)
	var bark: ShaderMaterial = ShaderMaterial.new()
	bark.shader = _BARK_SHADER
	bark.set_shader_parameter(&"macro_noise", noise)
	bark.set_shader_parameter(&"color", species.bark)
	bark.set_shader_parameter(&"bands", 1.0 if species.has_bands else 0.0)
	var far: ShaderMaterial = _far_material(species.tint, noise)
	far.set_shader_parameter(&"bark", species.bark)
	far.set_shader_parameter(&"deciduous", is_deciduous)
	var stages: Array[ArrayMesh] = []
	for detail: int in TreeMeshBuilder.Detail.size():
		var builder: TreeMeshBuilder = TreeMeshBuilder.create(species, detail as TreeMeshBuilder.Detail)
		var result: ArrayMesh = ArrayMesh.new()
		builder.wood.append_to(result, bark)
		builder.leaves.append_to(
			result, far if detail == TreeMeshBuilder.Detail.FAR else foliage
		)
		stages.append(result)
	meshes.append(stages)


static func _far_material(tint: Color, noise: Texture2D) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _FAR_SHADER
	material.set_shader_parameter(&"macro_noise", noise)
	material.set_shader_parameter(&"tint", tint)
	return material
