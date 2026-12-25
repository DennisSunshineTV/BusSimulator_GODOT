class_name WorldMaterials
extends RefCounted
## Materialien der Spielwelt. Wird einmal erzeugt und von allen Kacheln geteilt.

const _TERRAIN_SHADER: Shader = preload("res://src/world/terrain/terrain.gdshader")
const _SURROUNDINGS_SHADER: Shader = preload("res://src/world/surroundings/surroundings_ground.gdshader")
const _ROAD_SHADER: Shader = preload("res://src/world/roads/road.gdshader")
## Reihenfolge entspricht WorldTypes.Ground; unter Gebüsch wächst Wiese.
const GROUND_SURFACES: Array[StringName] = [
	SurfaceRecipes.GRASS, SurfaceRecipes.LAWN, SurfaceRecipes.CROP, SurfaceRecipes.SOIL,
	SurfaceRecipes.STUBBLE, SurfaceRecipes.FOREST_FLOOR, SurfaceRecipes.GRAVEL,
	SurfaceRecipes.ASPHALT, SurfaceRecipes.ROCK, SurfaceRecipes.SOIL,
]
const _FACADE_SHADER: Shader = preload("res://src/world/buildings/facade.gdshader")
const _STONEWORK_SHADER: Shader = preload("res://src/world/roads/stonework.gdshader")
const _IRONWORK_SHADER: Shader = preload("res://src/world/roads/ironwork.gdshader")
const _WIRE_SHADER: Shader = preload("res://src/world/props/wire.gdshader")
const _PANE_SHADER: Shader = preload("res://src/world/props/pane.gdshader")
const _LAMP_LENS_SHADER: Shader = preload("res://src/world/props/lamp_lens.gdshader")
const _WATER_SHADER: Shader = preload("res://src/world/water/water.gdshader")
const _OPENING_SHADER: Shader = preload("res://src/world/buildings/opening.gdshader")
## Reihenfolge entspricht BuildingStyle.Layer.
const _FACADE_SURFACES: Array[StringName] = [
	SurfaceRecipes.PLASTER, SurfaceRecipes.BRICK, SurfaceRecipes.WOOD, SurfaceRecipes.CONCRETE,
	SurfaceRecipes.ROOF_TILES, SurfaceRecipes.STONE_WALL, SurfaceRecipes.GRAVEL,
	SurfaceRecipes.CONCRETE, SurfaceRecipes.SLATE, SurfaceRecipes.PLAIN_TILES, SurfaceRecipes.BLOCKS,
]
## Baustoffe mit eigener Farbe, die nur leicht getönt werden.
const _COLORED_SURFACES: Array[StringName] = [
	SurfaceRecipes.BRICK, SurfaceRecipes.STONE_WALL, SurfaceRecipes.SLATE
]
const _ROAD_SURFACES: Dictionary[WorldTypes.Surface, StringName] = {
	WorldTypes.Surface.ASPHALT: SurfaceRecipes.ASPHALT,
	WorldTypes.Surface.PAVING: SurfaceRecipes.PAVING,
	WorldTypes.Surface.COBBLE: SurfaceRecipes.COBBLE,
	WorldTypes.Surface.GRAVEL: SurfaceRecipes.GRAVEL,
	WorldTypes.Surface.DIRT: SurfaceRecipes.SOIL,
	WorldTypes.Surface.CONCRETE: SurfaceRecipes.CONCRETE,
	WorldTypes.Surface.CLAY: SurfaceRecipes.PLASTER, WorldTypes.Surface.TURF: SurfaceRecipes.LAWN,
	WorldTypes.Surface.SAND: SurfaceRecipes.PLASTER,
}
## Beläge, die eine vorhandene Textur umfärben.
const _TINTS: Dictionary[WorldTypes.Surface, Color] = {
	WorldTypes.Surface.CLAY: Color(0.58, 0.29, 0.2), WorldTypes.Surface.TURF: Color(0.72, 1.0, 0.62),
	WorldTypes.Surface.SAND: Color(0.84, 0.74, 0.58),
}
const _COURT_SHADER: Shader = preload("res://src/world/yards/court.gdshader")

static var _ground_arrays: Array[Texture2DArray] = []
static var _facade_arrays: Array[Texture2DArray] = []
static var _facade_gains: PackedFloat32Array = []
static var _crack_map: ImageTexture
## Bilder der Bodenpflanzen in der Reihenfolge von [enum HerbPlan.Kind]: Farbe, Normalen, ORM.
static var herb_arrays: Array[Texture2DArray] = []

var terrain: ShaderMaterial = ShaderMaterial.new()
## Boden außerhalb des Spielgebiets.
var surroundings: ShaderMaterial = ShaderMaterial.new()
var sidewalk: ShaderMaterial
## Gehwegbeläge in der Reihenfolge von [enum StreetCharacter.Walk].
var walks: Array[ShaderMaterial] = []
var concrete: ShaderMaterial
## Steine am Bach; Farbton aus den Eckpunkten.
var boulder: ShaderMaterial
## Rinnen, Bordsteine und Einfassungen.
var stonework: ShaderMaterial = ShaderMaterial.new()
var ironwork: ShaderMaterial = ShaderMaterial.new()
var metal: ShaderMaterial
var zinc: ShaderMaterial
## Lackierte Teile; Farbe aus den Eckpunkten.
var paint: ShaderMaterial
var glass: ShaderMaterial = ShaderMaterial.new()
## Leuchtscheiben der Straßenlaternen.
var lamp_lens: ShaderMaterial = ShaderMaterial.new()
var wire: ShaderMaterial = ShaderMaterial.new()
var court_lines: ShaderMaterial = ShaderMaterial.new()
var water: ShaderMaterial = ShaderMaterial.new()
var facade: ShaderMaterial = ShaderMaterial.new()
var opening: ShaderMaterial = ShaderMaterial.new()
var plots: PlotMaterials

## Bodenarten der Welt als Textur, von Gelände und Gras gelesen.
var ground_map: ImageTexture
## Ackerparzellen der Welt und der Stand ihrer Früchte.
var field_map: ImageTexture
var crops: CropTable = CropTable.new()

var _roads: Dictionary[WorldTypes.Surface, ShaderMaterial] = {}
var _building_kit: BuildingKit
var _yard_kit: YardKit
var _fixture_kit: FixtureKit
var _plot_kit: PlotKit
## Je Sammlung eine Sperre, damit niemand auf fremde Teile wartet.
var _kit_mutexes: Array[Mutex] = [Mutex.new(), Mutex.new(), Mutex.new(), Mutex.new()]
var _library: MaterialLibrary = MaterialLibrary.shared()


## Setzt voraus, dass [method MaterialLibrary.build] abgeschlossen ist.
func create(world: WorldData) -> void:
	if _ground_arrays.is_empty():
		_ground_arrays = _library.create_texture_arrays(_terrain_surfaces())
		_facade_arrays = _library.create_texture_arrays(_FACADE_SURFACES)
		for id: StringName in _FACADE_SURFACES:
			var tone: float = 1.0 if id in _COLORED_SURFACES else 1.0 / _library.mean_luminance(id)
			_facade_gains.append(tone)
		_crack_map = _create_crack_map()
		herb_arrays = _library.create_texture_arrays(SurfaceRecipes.HERBS)
	_create_terrain(world)
	_create_facades()
	for surface: WorldTypes.Surface in _ROAD_SURFACES:
		_roads[surface] = _create_road(_ROAD_SURFACES[surface], surface == WorldTypes.Surface.ASPHALT)
		_roads[surface].set_shader_parameter(&"tint", _TINTS.get(surface, Color.WHITE))
	court_lines.shader = _COURT_SHADER
	court_lines.set_shader_parameter(&"macro_noise", MacroNoise.shared())
	stonework.shader = _STONEWORK_SHADER
	stonework.set_shader_parameter(&"macro_noise", MacroNoise.shared())
	stonework.set_shader_parameter(
		&"grain_map", _library.get_material(SurfaceRecipes.PLASTER).albedo_texture
	)
	stonework.set_shader_parameter(&"grain_gain", 1.0 / _library.mean_luminance(SurfaceRecipes.PLASTER))
	sidewalk = _library.create_weathered(SurfaceRecipes.SIDEWALK)
	concrete = _library.create_weathered(SurfaceRecipes.CONCRETE)
	boulder = _library.create_weathered(SurfaceRecipes.ROCK)
	boulder.set_shader_parameter(&"world_mapped", true)
	boulder.set_shader_parameter(&"painted", true)
	boulder.set_shader_parameter(&"tile_size", 1.4)
	# Graues Betonpflaster und eine feinere, hellere Asphaltdecke als auf der Fahrbahn.
	var pavers: ShaderMaterial = _library.create_weathered(SurfaceRecipes.PAVING)
	pavers.set_shader_parameter(&"tint", Color(0.86, 0.92, 0.95))
	var tarmac: ShaderMaterial = _library.create_weathered(SurfaceRecipes.ASPHALT)
	tarmac.set_shader_parameter(&"tint", Color(1.22, 1.2, 1.17))
	walks = [sidewalk, pavers, tarmac]
	ironwork.shader = _IRONWORK_SHADER
	ironwork.set_shader_parameter(&"macro_noise", MacroNoise.shared())
	metal = _library.create_weathered_plain(Color(0.56, 0.58, 0.6), 0.45, 0.85)
	zinc = _library.create_weathered_plain(Color(0.42, 0.43, 0.45), 0.5, 0.6)
	paint = _library.create_weathered_plain(Color.WHITE, 0.5, 0.0, true)
	glass.shader = _PANE_SHADER
	lamp_lens.shader = _LAMP_LENS_SHADER
	wire.shader = _WIRE_SHADER
	water.shader = _WATER_SHADER
	water.set_shader_parameter(&"macro_noise", MacroNoise.shared())
	plots = PlotMaterials.create(self)


func create_surroundings(data: SurroundingsData) -> void:
	surroundings.shader = _SURROUNDINGS_SHADER
	surroundings.set_shader_parameter(&"macro_noise", MacroNoise.shared())
	surroundings.set_shader_parameter(&"crop_table", crops.texture)
	surroundings.set_shader_parameter(&"ground_map", ImageTexture.create_from_image(data.ground_map))
	surroundings.set_shader_parameter(&"field_map", ImageTexture.create_from_image(data.field_map))
	surroundings.set_shader_parameter(&"map_origin", data.map_origin)
	surroundings.set_shader_parameter(&"map_step", data.map_step)
	surroundings.set_shader_parameter(&"ground_colors", ground_colors())
	var houses: Rect2 = data.house_area
	surroundings.set_shader_parameter(
		&"house_area", Vector4(houses.position.x, houses.position.y, houses.end.x, houses.end.y)
	)


## Baut alle Sammlungen von Bauteilen im Hintergrund, bevor die ersten Kacheln sie brauchen.
func build_kits() -> void:
	for kit: Callable in [building_kit, yard_kit, fixture_kit, plot_kit] as Array[Callable]:
		Jobs.submit(kit, Callable())


## Vorgefertigte Bauteile; entstehen spätestens beim ersten Zugriff.
func building_kit() -> BuildingKit:
	_kit_mutexes[0].lock()
	if _building_kit == null:
		_building_kit = BuildingKit.new(self)
	_kit_mutexes[0].unlock()
	return _building_kit


func yard_kit() -> YardKit:
	_kit_mutexes[1].lock()
	if _yard_kit == null:
		_yard_kit = YardKit.new(self)
	_kit_mutexes[1].unlock()
	return _yard_kit


func fixture_kit() -> FixtureKit:
	_kit_mutexes[2].lock()
	if _fixture_kit == null:
		_fixture_kit = FixtureKit.new(self)
	_kit_mutexes[2].unlock()
	return _fixture_kit


func plot_kit() -> PlotKit:
	_kit_mutexes[3].lock()
	if _plot_kit == null:
		_plot_kit = PlotKit.new(self)
	_kit_mutexes[3].unlock()
	return _plot_kit


func road(surface: WorldTypes.Surface) -> ShaderMaterial:
	return _roads[surface]


func _create_terrain(world: WorldData) -> void:
	terrain.shader = _TERRAIN_SHADER
	terrain.set_shader_parameter(&"albedo_maps", _ground_arrays[0])
	terrain.set_shader_parameter(&"normal_maps", _ground_arrays[1])
	terrain.set_shader_parameter(&"orm_maps", _ground_arrays[2])
	terrain.set_shader_parameter(&"macro_noise", MacroNoise.shared())
	var map: Image = Image.create_from_data(
		world.grid_size.x, world.grid_size.y, false, Image.FORMAT_R8, world.ground
	)
	ground_map = ImageTexture.create_from_image(map)
	terrain.set_shader_parameter(&"ground_map", ground_map)
	field_map = ImageTexture.create_from_image(Image.create_from_data(
		world.grid_size.x, world.grid_size.y, false, Image.FORMAT_RG8, world.fields
	))
	terrain.set_shader_parameter(&"field_map", field_map)
	terrain.set_shader_parameter(&"crop_table", crops.texture)
	terrain.set_shader_parameter(&"map_origin", world.grid_origin)
	terrain.set_shader_parameter(&"map_step", world.grid_step)
	var tiles: PackedFloat32Array = []
	for id: StringName in _terrain_surfaces():
		tiles.append(_library.tile_size_of(id))
	terrain.set_shader_parameter(&"tile_sizes", tiles)
	terrain.set_shader_parameter(&"ground_colors", ground_colors())


## Alle Bodenarten, dahinter der Bruchstein für Stützmauern steiler Böschungen.
static func _terrain_surfaces() -> Array[StringName]:
	var result: Array[StringName] = GROUND_SURFACES.duplicate()
	result.append(SurfaceRecipes.STONE_WALL)
	return result


## Mittlere Farbe je Bodenart, linear.
func ground_colors() -> PackedVector3Array:
	var result: PackedVector3Array = []
	for id: StringName in GROUND_SURFACES:
		var color: Color = _library.average_of(id)
		result.append(Vector3(color.r, color.g, color.b))
	return result


func _create_facades() -> void:
	facade.shader = _FACADE_SHADER
	facade.set_shader_parameter(&"albedo_maps", _facade_arrays[0])
	facade.set_shader_parameter(&"normal_maps", _facade_arrays[1])
	facade.set_shader_parameter(&"orm_maps", _facade_arrays[2])
	facade.set_shader_parameter(&"macro_noise", MacroNoise.shared())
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
	material.set_shader_parameter(&"macro_noise", MacroNoise.shared())
	material.set_shader_parameter(&"crack_map", _crack_map)
	material.set_shader_parameter(&"tile_size", _library.tile_size_of(id))
	material.set_shader_parameter(&"is_asphalt", asphalt)
	return material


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
