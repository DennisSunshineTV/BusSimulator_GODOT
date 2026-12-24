class_name PlotMaterials
extends RefCounted
## Materialien der Grundstücke, von allen Kacheln geteilt.

enum Hedge { EVERGREEN, BEECH }

## So weit sind einzelne Zweige an Hecken zu sehen.
const SPRIG_RANGE: float = 55.0
const _WIRE_SHADER: Shader = preload("res://src/world/plots/mesh_fence.gdshader")
const _HEDGE_SHADER: Shader = preload("res://src/world/plots/hedge.gdshader")
const _HEDGE_SPRIGS: Array[StringName] = [SurfaceRecipes.SPRIG_THUJA, SurfaceRecipes.SPRIG_BEECH]

## Reihenfolge wie [enum Plot.Paving].
var paving: Array[ShaderMaterial] = []
var hedge: ShaderMaterial
var hedge_leaves: Array[ShaderMaterial] = []
var wire: ShaderMaterial = ShaderMaterial.new()

var _world_materials: WorldMaterials
var _kit: PlotKit
var _kit_mutex: Mutex = Mutex.new()


## Setzt voraus, dass [method MaterialLibrary.build] abgeschlossen ist.
static func create(world_materials: WorldMaterials) -> PlotMaterials:
	var library: MaterialLibrary = MaterialLibrary.shared()
	var materials: PlotMaterials = PlotMaterials.new()
	materials._world_materials = world_materials
	materials.paving = [
		library.create_weathered(SurfaceRecipes.PAVING), world_materials.sidewalk,
		library.create_weathered(SurfaceRecipes.COBBLE), library.create_weathered(SurfaceRecipes.GRAVEL),
		world_materials.concrete, library.create_weathered(SurfaceRecipes.SOIL),
	]
	materials.hedge = library.create_weathered(SurfaceRecipes.HEDGE)
	# Heckenstücke wiederholen sich; ihre Textur läuft über die Stöße hinweg weiter.
	materials.hedge.set_shader_parameter(&"world_mapped", true)
	materials.hedge.set_shader_parameter(&"painted", true)
	materials.wire.shader = _WIRE_SHADER
	for kind: int in Hedge.size():
		var source: ORMMaterial3D = library.get_material(_HEDGE_SPRIGS[kind])
		var leaves: ShaderMaterial = ShaderMaterial.new()
		leaves.shader = _HEDGE_SHADER
		leaves.set_shader_parameter(&"leaves", source.albedo_texture)
		leaves.set_shader_parameter(&"leaf_normals", source.normal_texture)
		leaves.set_shader_parameter(&"leaf_details", source.orm_texture)
		leaves.set_shader_parameter(&"is_deciduous", kind == Hedge.BEECH)
		leaves.set_shader_parameter(&"reach", SPRIG_RANGE)
		materials.hedge_leaves.append(leaves)
	return materials


## Vorgefertigte Bauteile; entstehen beim ersten Zugriff, meist in einem Hintergrundthread.
func kit() -> PlotKit:
	_kit_mutex.lock()
	if _kit == null:
		_kit = PlotKit.new(_world_materials)
	_kit_mutex.unlock()
	return _kit
