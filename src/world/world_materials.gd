class_name WorldMaterials
extends RefCounted
## Materialien der Spielwelt. Wird einmal erzeugt und von allen Kacheln geteilt.

const _TERRAIN_SHADER: Shader = preload("res://src/world/terrain/terrain.gdshader")
const _HORIZON_SHADER: Shader = preload("res://src/world/terrain/horizon.gdshader")
const _ROAD_SHADER: Shader = preload("res://src/world/roads/road.gdshader")
## Reihenfolge entspricht WorldTypes.Ground.
const _GROUND_SURFACES: Array[StringName] = [
	SurfaceRecipes.GRASS, SurfaceRecipes.LAWN, SurfaceRecipes.CROP, SurfaceRecipes.SOIL,
	SurfaceRecipes.STUBBLE, SurfaceRecipes.FOREST_FLOOR, SurfaceRecipes.GRAVEL,
	SurfaceRecipes.ASPHALT, SurfaceRecipes.ROCK, SurfaceRecipes.SOIL,
]
const _FACADE_SHADER: Shader = preload("res://src/world/buildings/facade.gdshader")
const _WIRE_SHADER: Shader = preload("res://src/world/props/wire.gdshader")
const _WATER_SHADER: Shader = preload("res://src/world/water/water.gdshader")
const _OPENING_SHADER: Shader = preload("res://src/world/buildings/opening.gdshader")
## Reihenfolge entspricht BuildingStyle.Layer.
const _FACADE_SURFACES: Array[StringName] = [
	SurfaceRecipes.PLASTER, SurfaceRecipes.BRICK, SurfaceRecipes.WOOD, SurfaceRecipes.CONCRETE,
	SurfaceRecipes.ROOF_TILES, SurfaceRecipes.STONE_WALL, SurfaceRecipes.GRAVEL,
	SurfaceRecipes.CONCRETE,
]
## Baustoffe mit eigener Farbe, die nur leicht getönt werden.
const _COLORED_SURFACES: Array[StringName] = [SurfaceRecipes.BRICK, SurfaceRecipes.STONE_WALL]
const _ROAD_SURFACES: Dictionary[WorldTypes.Surface, StringName] = {
	WorldTypes.Surface.ASPHALT: SurfaceRecipes.ASPHALT,
	WorldTypes.Surface.PAVING: SurfaceRecipes.PAVING,
	WorldTypes.Surface.COBBLE: SurfaceRecipes.COBBLE,
	WorldTypes.Surface.GRAVEL: SurfaceRecipes.GRAVEL,
	WorldTypes.Surface.DIRT: SurfaceRecipes.SOIL,
	WorldTypes.Surface.CONCRETE: SurfaceRecipes.CONCRETE,
}

static var _ground_arrays: Array[Texture2DArray] = []
static var _facade_arrays: Array[Texture2DArray] = []
static var _facade_gains: PackedFloat32Array = []
static var _macro_noise: ImageTexture
static var _crack_map: ImageTexture

var terrain: ShaderMaterial = ShaderMaterial.new()
var horizon: ShaderMaterial = ShaderMaterial.new()
var sidewalk: Material
var concrete: Material
var metal: StandardMaterial3D = StandardMaterial3D.new()
var zinc: StandardMaterial3D = StandardMaterial3D.new()
## Lackierte Teile; Farbe aus den Eckpunkten.
var paint: StandardMaterial3D = StandardMaterial3D.new()
var glass: StandardMaterial3D = StandardMaterial3D.new()
var wire: ShaderMaterial = ShaderMaterial.new()
var water: ShaderMaterial = ShaderMaterial.new()
var facade: ShaderMaterial = ShaderMaterial.new()
var opening: ShaderMaterial = ShaderMaterial.new()

## Bodenarten der Welt als Textur, von Gelände und Gras gelesen.
var ground_map: ImageTexture

var _roads: Dictionary[WorldTypes.Surface, ShaderMaterial] = {}
var _library: MaterialLibrary = MaterialLibrary.shared()


## Setzt voraus, dass [method MaterialLibrary.build] abgeschlossen ist.
func create(world: WorldData) -> void:
	if _ground_arrays.is_empty():
		_ground_arrays = _library.create_texture_arrays(_GROUND_SURFACES)
		_facade_arrays = _library.create_texture_arrays(_FACADE_SURFACES)
		for id: StringName in _FACADE_SURFACES:
			var tone: float = 1.0 if id in _COLORED_SURFACES else 1.0 / _library.mean_luminance(id)
			_facade_gains.append(tone)
		_macro_noise = _create_macro_noise()
		_crack_map = _create_crack_map()
	_create_terrain(world)
	_create_facades()
	horizon.shader = _HORIZON_SHADER
	horizon.set_shader_parameter(&"macro_noise", _macro_noise)
	for surface: WorldTypes.Surface in _ROAD_SURFACES:
		_roads[surface] = _create_road(_ROAD_SURFACES[surface], surface == WorldTypes.Surface.ASPHALT)
	sidewalk = _library.get_material(SurfaceRecipes.SIDEWALK)
	concrete = _library.get_material(SurfaceRecipes.CONCRETE)
	metal.albedo_color = Color(0.56, 0.58, 0.6)
	metal.metallic = 0.85
	metal.roughness = 0.45
	zinc.albedo_color = Color(0.42, 0.43, 0.45)
	zinc.metallic = 0.6
	zinc.roughness = 0.5
	zinc.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.5
	glass.albedo_color = Color(0.55, 0.62, 0.62, 0.22)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	wire.shader = _WIRE_SHADER
	water.shader = _WATER_SHADER
	water.set_shader_parameter(&"macro_noise", _macro_noise)


func road(surface: WorldTypes.Surface) -> ShaderMaterial:
	return _roads[surface]


static func macro_noise() -> ImageTexture:
	return _macro_noise


func _create_terrain(world: WorldData) -> void:
	terrain.shader = _TERRAIN_SHADER
	terrain.set_shader_parameter(&"albedo_maps", _ground_arrays[0])
	terrain.set_shader_parameter(&"normal_maps", _ground_arrays[1])
	terrain.set_shader_parameter(&"orm_maps", _ground_arrays[2])
	terrain.set_shader_parameter(&"macro_noise", _macro_noise)
	var map: Image = Image.create_from_data(
		world.grid_size.x, world.grid_size.y, false, Image.FORMAT_R8, world.ground
	)
	ground_map = ImageTexture.create_from_image(map)
	terrain.set_shader_parameter(&"ground_map", ground_map)
	terrain.set_shader_parameter(&"map_origin", world.grid_origin)
	terrain.set_shader_parameter(&"map_step", world.grid_step)
	var tiles: PackedFloat32Array = []
	for id: StringName in _GROUND_SURFACES:
		tiles.append(_library.tile_size_of(id))
	terrain.set_shader_parameter(&"tile_sizes", tiles)


func _create_facades() -> void:
	facade.shader = _FACADE_SHADER
	facade.set_shader_parameter(&"albedo_maps", _facade_arrays[0])
	facade.set_shader_parameter(&"normal_maps", _facade_arrays[1])
	facade.set_shader_parameter(&"orm_maps", _facade_arrays[2])
	facade.set_shader_parameter(&"macro_noise", _macro_noise)
	var tiles: PackedFloat32Array = []
	for id: StringName in _FACADE_SURFACES:
		tiles.append(_library.tile_size_of(id))
	facade.set_shader_parameter(&"tile_sizes", tiles)
	facade.set_shader_parameter(&"gains", _facade_gains)
	opening.shader = _OPENING_SHADER


func _create_road(id: StringName, asphalt: bool) -> ShaderMaterial:
	var source: ORMMaterial3D = _library.get_material(id)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _ROAD_SHADER
	material.set_shader_parameter(&"albedo_map", source.albedo_texture)
	material.set_shader_parameter(&"normal_map", source.normal_texture)
	material.set_shader_parameter(&"orm_map", source.orm_texture)
	material.set_shader_parameter(&"macro_noise", _macro_noise)
	material.set_shader_parameter(&"crack_map", _crack_map)
	material.set_shader_parameter(&"tile_size", _library.tile_size_of(id))
	material.set_shader_parameter(&"wear", 1.0 if asphalt else 0.0)
	return material


## Zwei unabhängige, großflächige Rauschfelder in Rot und Grün.
static func _create_macro_noise() -> ImageTexture:
	const SIZE: int = 256
	var channels: Array[PackedByteArray] = []
	for seed_value: int in [501, 502] as Array[int]:
		var noise: FastNoiseLite = FastNoiseLite.new()
		noise.seed = seed_value
		noise.frequency = 5.0 / SIZE
		noise.fractal_octaves = 5
		channels.append(noise.get_seamless_image(SIZE, SIZE).get_data())
	var data: PackedByteArray = []
	data.resize(SIZE * SIZE * 2)
	for index: int in SIZE * SIZE:
		data[index * 2] = channels[0][index]
		data[index * 2 + 1] = channels[1][index]
	return _with_mipmaps(Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RG8, data))


## Dünne Risslinien aus den Rändern eines verzerrten Zellmusters.
static func _create_crack_map() -> ImageTexture:
	const SIZE: int = 512
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 611
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 6.0 / SIZE
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	noise.domain_warp_enabled = true
	noise.domain_warp_amplitude = 26.0
	noise.domain_warp_frequency = 14.0 / SIZE
	var data: PackedByteArray = noise.get_seamless_image(SIZE, SIZE).get_data()
	for index: int in data.size():
		data[index] = int(255.0 * (1.0 - smoothstep(2.0, 9.0, data[index])))
	return _with_mipmaps(Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_L8, data))


static func _with_mipmaps(image: Image) -> ImageTexture:
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
