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


static func all() -> Array[SurfaceRecipe]:
	return [_asphalt(), _concrete(), _plaster(), _grass(), _fabric()]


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
	recipe.resolution = 1024
	recipe.tile_size = 4.0
	recipe.relief = 0.03
	recipe.roughness_low = 1.0
	recipe.roughness_high = 0.85
	recipe.cavity = 0.75
	recipe.set_palette(
		[Color(0.23, 0.27, 0.12), Color(0.31, 0.37, 0.16), Color(0.38, 0.44, 0.2),
		Color(0.5, 0.51, 0.28)]
	)
	recipe.layers = [
		NoiseLayer.fractal(170.0, 3, 0.6, 0.45).with_seed(41),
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
