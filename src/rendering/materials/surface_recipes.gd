class_name SurfaceRecipes
extends RefCounted
## Alle prozeduralen Oberflächen des Spiels.
##
## Farben sind sRGB und an gemessene Reflexionsgrade angelehnt: Asphalt rund 8–12 %,
## Beton 30–40 %, heller Putz 55–65 %, Gras 10–15 %.

const ASPHALT: StringName = &"asphalt"
const CONCRETE: StringName = &"concrete"
const PLASTER: StringName = &"plaster"
const GRASS: StringName = &"grass"
const FABRIC: StringName = &"fabric"
const LAWN: StringName = &"lawn"
const CROP: StringName = &"crop"
const SOIL: StringName = &"soil"
const STUBBLE: StringName = &"stubble"
const FOREST_FLOOR: StringName = &"forest_floor"
const GRAVEL: StringName = &"gravel"
const ROCK: StringName = &"rock"
const PAVING: StringName = &"paving"
const COBBLE: StringName = &"cobble"
const SIDEWALK: StringName = &"sidewalk"
const ROOF_TILES: StringName = &"roof_tiles"
const BRICK: StringName = &"brick"
const WOOD: StringName = &"wood"
const STONE_WALL: StringName = &"stone_wall"


static func all() -> Array[SurfaceRecipe]:
	return [
		_asphalt(), _concrete(), _plaster(), _grass(), _fabric(), _lawn(), _crop(), _soil(),
		_stubble(), _forest_floor(), _gravel(), _rock(), _paving(), _cobble(), _sidewalk(),
		_roof_tiles(), _brick(), _wood(), _stone_wall(),
	]


## Splittmastixasphalt: Körner bis etwa 8 mm in dunklem Bitumen.
static func _asphalt() -> SurfaceRecipe:
	var recipe: SurfaceRecipe = SurfaceRecipe.new(ASPHALT)
	recipe.resolution = 1024
	recipe.tile_size = 2.0
	recipe.relief = 0.0035
	recipe.roughness_low = 0.95
	recipe.roughness_high = 0.78
	recipe.cavity = 0.6
	recipe.set_palette(
		[Color(0.23, 0.23, 0.235), Color(0.32, 0.32, 0.325), Color(0.36, 0.355, 0.35),
		Color(0.48, 0.47, 0.455)]
	)
	recipe.layers = [
		NoiseLayer.grains(230.0, 0.7, 0.35).with_seed(11),
		NoiseLayer.cells(230.0, 0.3, 0.7).with_seed(11),
		NoiseLayer.fractal(420.0, 2, 0.15, 0.1).with_seed(12),
		NoiseLayer.fractal(3.0, 4, 0.0, 0.35).with_seed(13),
	]
	return recipe


static func _concrete() -> SurfaceRecipe:
	var recipe: SurfaceRecipe = SurfaceRecipe.new(CONCRETE)
	recipe.tile_size = 2.0
	recipe.relief = 0.003
	recipe.roughness_low = 0.95
	recipe.roughness_high = 0.82
	recipe.cavity = 0.35
	recipe.set_palette(
		[Color(0.57, 0.565, 0.55), Color(0.63, 0.625, 0.61), Color(0.68, 0.675, 0.66)]
	)
	recipe.layers = [
		NoiseLayer.fractal(4.0, 5, 0.25, 0.7).with_seed(21),
		NoiseLayer.fractal(90.0, 3, 0.35, 0.25).with_seed(22),
	]
	return recipe


## Fassaden-Reibeputz mit etwa 3 mm Körnung.
static func _plaster() -> SurfaceRecipe:
	var recipe: SurfaceRecipe = SurfaceRecipe.new(PLASTER)
	recipe.tile_size = 1.0
	recipe.relief = 0.0025
	recipe.roughness_low = 0.97
	recipe.roughness_high = 0.9
	recipe.cavity = 0.3
	recipe.set_palette([Color(0.76, 0.74, 0.69), Color(0.83, 0.81, 0.76), Color(0.87, 0.85, 0.8)])
	recipe.layers = [
		NoiseLayer.grains(130.0, 0.6, 0.15).with_seed(31),
		NoiseLayer.fractal(60.0, 3, 0.5, 0.2).with_seed(32),
		NoiseLayer.fractal(3.0, 4, 0.0, 0.6).with_seed(33),
	]
	return recipe


static func _grass() -> SurfaceRecipe:
	var recipe: SurfaceRecipe = SurfaceRecipe.new(GRASS)
	recipe.tile_size = 3.0
	recipe.relief = 0.03
	recipe.roughness_low = 1.0
	recipe.roughness_high = 0.85
	recipe.cavity = 0.75
	recipe.set_palette(
		[Color(0.2, 0.23, 0.11), Color(0.27, 0.32, 0.15), Color(0.34, 0.38, 0.19),
		Color(0.46, 0.45, 0.27)]
	)
	recipe.layers = [
		NoiseLayer.fractal(110.0, 3, 0.6, 0.45).with_seed(41),
		NoiseLayer.fractal(28.0, 3, 0.35, 0.25).with_seed(42),
		NoiseLayer.fractal(3.0, 4, 0.0, 0.5).with_seed(43),
	]
	return recipe


## Fahrgastsitz: kurzfloriger Velours.
static func _fabric() -> SurfaceRecipe:
	var recipe: SurfaceRecipe = SurfaceRecipe.new(FABRIC)
	recipe.tile_size = 0.4
	recipe.relief = 0.0008
	recipe.roughness_low = 1.0
	recipe.roughness_high = 0.95
	recipe.cavity = 0.5
	recipe.set_palette([Color(0.07, 0.11, 0.24), Color(0.11, 0.17, 0.35), Color(0.17, 0.25, 0.46)])
	recipe.layers = [
		NoiseLayer.fractal(150.0, 2, 0.7, 0.6).with_seed(51),
		NoiseLayer.fractal(8.0, 3, 0.1, 0.35).with_seed(52),
	]
	return recipe


## Kurzform für Böden: Rauheit und Farben, dazu grobe, feine und großflächige Struktur.
static func _soil_like(
	id: StringName, tile: float, relief: float, colors: PackedColorArray, seed_value: int
) -> SurfaceRecipe:
	var recipe: SurfaceRecipe = SurfaceRecipe.new(id)
	recipe.tile_size = tile
	recipe.relief = relief
	recipe.roughness_low = 1.0
	recipe.roughness_high = 0.9
	recipe.cavity = 0.7
	recipe.set_palette(colors)
	recipe.layers = [
		NoiseLayer.fractal(90.0, 3, 0.55, 0.45).with_seed(seed_value),
		NoiseLayer.fractal(18.0, 4, 0.45, 0.35).with_seed(seed_value + 1),
		NoiseLayer.fractal(3.0, 3, 0.0, 0.35).with_seed(seed_value + 2),
	]
	return recipe


static func _lawn() -> SurfaceRecipe:
	return _soil_like(LAWN, 3.0, 0.012, [
		Color(0.21, 0.26, 0.11), Color(0.28, 0.35, 0.16), Color(0.34, 0.41, 0.2),
		Color(0.41, 0.46, 0.25)
	], 61)


static func _crop() -> SurfaceRecipe:
	return _soil_like(CROP, 3.0, 0.05, [
		Color(0.26, 0.27, 0.13), Color(0.4, 0.43, 0.19), Color(0.52, 0.53, 0.25),
		Color(0.64, 0.61, 0.34)
	], 65)


static func _soil() -> SurfaceRecipe:
	return _soil_like(SOIL, 3.0, 0.06, [
		Color(0.27, 0.2, 0.14), Color(0.37, 0.28, 0.2), Color(0.44, 0.34, 0.25),
		Color(0.52, 0.42, 0.32)
	], 69)


static func _stubble() -> SurfaceRecipe:
	return _soil_like(STUBBLE, 3.0, 0.04, [
		Color(0.38, 0.31, 0.2), Color(0.56, 0.48, 0.31), Color(0.66, 0.58, 0.39),
		Color(0.76, 0.69, 0.49)
	], 73)


static func _forest_floor() -> SurfaceRecipe:
	return _soil_like(FOREST_FLOOR, 3.0, 0.05, [
		Color(0.16, 0.12, 0.08), Color(0.26, 0.2, 0.12), Color(0.33, 0.27, 0.16),
		Color(0.31, 0.34, 0.17)
	], 77)


static func _gravel() -> SurfaceRecipe:
	var recipe: SurfaceRecipe = _soil_like(GRAVEL, 1.5, 0.015, [
		Color(0.36, 0.34, 0.31), Color(0.5, 0.48, 0.44), Color(0.6, 0.58, 0.54),
		Color(0.71, 0.69, 0.65)
	], 81)
	recipe.layers.append(NoiseLayer.grains(70.0, 0.9, 0.35).with_seed(84))
	recipe.layers.append(NoiseLayer.cells(70.0, 0.1, 0.5).with_seed(84))
	return recipe


## Basaltische Schlacke, wie sie in den Brüchen der Region abgebaut wird.
static func _rock() -> SurfaceRecipe:
	var recipe: SurfaceRecipe = _soil_like(ROCK, 6.0, 0.35, [
		Color(0.24, 0.2, 0.18), Color(0.36, 0.3, 0.27), Color(0.45, 0.38, 0.34),
		Color(0.55, 0.48, 0.43)
	], 87)
	recipe.layers.append(NoiseLayer.grains(9.0, 0.8, 0.2).with_seed(90))
	return recipe


static func _paving() -> SurfaceRecipe:
	var recipe: SurfaceRecipe = _soil_like(PAVING, 2.0, 0.006, [
		Color(0.26, 0.25, 0.23), Color(0.45, 0.42, 0.4), Color(0.54, 0.5, 0.47),
		Color(0.62, 0.58, 0.55)
	], 91)
	recipe.resolution = 1024
	recipe.roughness_high = 0.82
	recipe.pattern = SurfacePattern.stones(10, 20, 0.1, 0.5)
	_soften_layers(recipe, 0.25)
	return recipe


static func _cobble() -> SurfaceRecipe:
	var recipe: SurfaceRecipe = _soil_like(COBBLE, 2.0, 0.018, [
		Color(0.2, 0.19, 0.18), Color(0.34, 0.34, 0.35), Color(0.43, 0.43, 0.44),
		Color(0.53, 0.52, 0.52)
	], 95)
	recipe.resolution = 1024
	recipe.roughness_high = 0.7
	recipe.pattern = SurfacePattern.stones(18, 18, 0.35, 0.6)
	_soften_layers(recipe, 0.35)
	return recipe


## Gehwegplatten 30 × 30 cm.
static func _sidewalk() -> SurfaceRecipe:
	var recipe: SurfaceRecipe = _soil_like(SIDEWALK, 1.8, 0.004, [
		Color(0.32, 0.31, 0.3), Color(0.54, 0.53, 0.51), Color(0.61, 0.6, 0.58),
		Color(0.67, 0.66, 0.64)
	], 99)
	recipe.resolution = 1024
	recipe.roughness_high = 0.85
	recipe.pattern = SurfacePattern.stones(6, 6, 0.035, 0.3)
	_soften_layers(recipe, 0.25)
	return recipe


## Dachpfannen, neutral hell; die Farbe gibt das Gebäude vor.
static func _roof_tiles() -> SurfaceRecipe:
	var recipe: SurfaceRecipe = _soil_like(ROOF_TILES, 2.4, 0.045, [
		Color(0.52, 0.52, 0.52), Color(0.72, 0.72, 0.72), Color(0.86, 0.86, 0.86),
		Color(1.0, 1.0, 1.0)
	], 103)
	recipe.roughness_low = 0.95
	recipe.roughness_high = 0.7
	recipe.pattern = SurfacePattern.roof_tiles(8, 7, 0.14)
	_soften_layers(recipe, 0.12)
	return recipe


static func _brick() -> SurfaceRecipe:
	var recipe: SurfaceRecipe = _soil_like(BRICK, 2.0, 0.006, [
		Color(0.62, 0.59, 0.54), Color(0.5, 0.3, 0.24), Color(0.57, 0.36, 0.28),
		Color(0.65, 0.43, 0.34)
	], 107)
	recipe.resolution = 1024
	recipe.pattern = SurfacePattern.stones(8, 26, 0.14, 0.4)
	_soften_layers(recipe, 0.2)
	return recipe


## Bruchsteinmauerwerk aus Basalt und Tuff mit hellen Mörtelfugen.
static func _stone_wall() -> SurfaceRecipe:
	var recipe: SurfaceRecipe = _soil_like(STONE_WALL, 2.4, 0.02, [
		Color(0.68, 0.65, 0.59), Color(0.44, 0.42, 0.39), Color(0.54, 0.5, 0.45),
		Color(0.66, 0.6, 0.51)
	], 115)
	recipe.resolution = 1024
	recipe.pattern = SurfacePattern.rubble(5, 10, 0.2, 0.7)
	_soften_layers(recipe, 0.5)
	return recipe


## Senkrechte Holzschalung, neutral hell zum Einfärben.
static func _wood() -> SurfaceRecipe:
	var recipe: SurfaceRecipe = _soil_like(WOOD, 2.0, 0.008, [
		Color(0.3, 0.3, 0.3), Color(0.66, 0.66, 0.66), Color(0.8, 0.8, 0.8), Color(0.95, 0.95, 0.95)
	], 111)
	recipe.pattern = SurfacePattern.stones(14, 2, 0.12, 0.35)
	_soften_layers(recipe, 0.3)
	return recipe


static func _soften_layers(recipe: SurfaceRecipe, factor: float) -> void:
	for layer: NoiseLayer in recipe.layers:
		layer.height_weight *= factor
		layer.tint_weight *= factor
