class_name SurfaceRecipes
extends RefCounted
## Alle prozeduralen Oberflächen des Spiels.
##
## Farben sind sRGB und an gemessene Reflexionsgrade angelehnt: Asphalt rund 8–12 %,
## Beton 25–35 %, heller Putz 55–65 %, Gras 10–15 %.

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
const PLAIN_TILES: StringName = &"plain_tiles"
const SLATE: StringName = &"slate"
const BRICK: StringName = &"brick"
const WOOD: StringName = &"wood"
const STONE_WALL: StringName = &"stone_wall"
const HEDGE: StringName = &"hedge"
const BARK_OAK: StringName = &"bark_oak"
const BARK_SPRUCE: StringName = &"bark_spruce"
const BARK_BEECH: StringName = &"bark_beech"
const BARK_BIRCH: StringName = &"bark_birch"


static func all() -> Array[SurfaceRecipe]:
	var list: Array[SurfaceRecipe] = []
	list.append_array(_paved())
	list.append_array(_walls())
	list.append_array(_roofs())
	list.append_array(_ground())
	list.append_array(_plants())
	list.append(_recipe(FABRIC, "fabric", 0.4, 0.002).with_colors([
		Color(0.07, 0.11, 0.24), Color(0.17, 0.25, 0.46)
	]).with_resolution(512))
	return list


static func _recipe(
	id: StringName, program: String, tile_size: float, reach: float
) -> SurfaceRecipe:
	return SurfaceRecipe.new(id, program, tile_size, reach)


static func _paved() -> Array[SurfaceRecipe]:
	return [
		_recipe(ASPHALT, "asphalt", 2.0, 0.008).with_colors([Color(0.265, 0.265, 0.27, 0.72)]),
		_recipe(CONCRETE, "concrete", 2.0, 0.01).with_colors([Color(0.58, 0.57, 0.55)]),
		_recipe(SIDEWALK, "slabs", 2.4, 0.012).with_colors([
			Color(0.55, 0.545, 0.53)
		]).with_values([8.0, 8.0, 0.006]),
		_recipe(PAVING, "pavers", 1.6, 0.014).with_colors([
			Color(0.47, 0.44, 0.42), Color(0.55, 0.51, 0.48)
		]).with_values([16.0]),
		_recipe(COBBLE, "setts", 2.0, 0.025).with_colors([
			Color(0.27, 0.27, 0.28), Color(0.46, 0.45, 0.44)
		]).with_values([2.0, 20.0, 10.0]),
	]


static func _walls() -> Array[SurfaceRecipe]:
	return [
		_recipe(PLASTER, "plaster", 1.2, 0.006).with_colors([Color(0.84, 0.82, 0.77)]),
		_recipe(BRICK, "brick", 2.0, 0.012).with_colors([
			Color(0.5, 0.27, 0.21), Color(0.58, 0.34, 0.26), Color(0.44, 0.24, 0.2),
			Color(0.6, 0.58, 0.54)
		]).with_values([8.0, 24.0]),
		_recipe(WOOD, "boards", 2.0, 0.02).with_values([14.0]),
		# Basaltlava, Grauwacke, Tuff und Sandstein, wie sie in der Pellenz gebrochen werden.
		_recipe(STONE_WALL, "rubble", 2.8, 0.04).with_colors([
			Color(0.36, 0.35, 0.35), Color(0.46, 0.44, 0.41), Color(0.56, 0.5, 0.42),
			Color(0.63, 0.57, 0.46), Color(0.64, 0.61, 0.55)
		]).with_values([10.0, 17.0]),
	]


static func _roofs() -> Array[SurfaceRecipe]:
	return [
		_recipe(ROOF_TILES, "roof_tiles", 2.4, 0.09).with_values([8.0, 7.0]),
		_recipe(PLAIN_TILES, "plain_tiles", 2.2, 0.03).with_values([12.0, 14.0]),
		_recipe(SLATE, "slate", 2.4, 0.02).with_colors([
			Color(0.24, 0.25, 0.28), Color(0.39, 0.41, 0.44)
		]).with_values([10.0, 16.0]),
	]


static func _ground() -> Array[SurfaceRecipe]:
	return [
		_recipe(GRASS, "turf", 2.4, 0.02).with_colors([
			Color(0.2, 0.2, 0.11), Color(0.25, 0.32, 0.14), Color(0.35, 0.43, 0.19),
			Color(0.49, 0.54, 0.27), Color(0, 0, 0), Color(0.64, 0.58, 0.38)
		]).with_turf(19.0, 0.0095, 1.0, 0.1),
		_recipe(LAWN, "turf", 1.6, 0.015).with_colors([
			Color(0.2, 0.22, 0.11), Color(0.25, 0.35, 0.14), Color(0.34, 0.45, 0.18),
			Color(0.45, 0.55, 0.25), Color(0, 0, 0), Color(0.61, 0.57, 0.36)
		]).with_turf(26.0, 0.0055, 0.95, 0.04),
		_recipe(CROP, "turf", 2.4, 0.03).with_colors([
			Color(0.38, 0.33, 0.18), Color(0.52, 0.47, 0.25), Color(0.66, 0.59, 0.33),
			Color(0.79, 0.72, 0.45), Color(0, 0, 0), Color(0.5, 0.54, 0.27)
		]).with_turf(22.0, 0.0105, 0.7, 0.14),
		_recipe(SOIL, "soil", 3.0, 0.08).with_colors([
			Color(0.3, 0.235, 0.175), Color(0.5, 0.42, 0.33)
		]).with_values([13.0, 0.05]),
		_recipe(STUBBLE, "stubble", 2.4, 0.05).with_colors([
			Color(0.4, 0.33, 0.25), Color(0.6, 0.5, 0.32), Color(0.84, 0.76, 0.55)
		]).with_values([18.0]),
		_recipe(FOREST_FLOOR, "forest_floor", 2.0, 0.04).with_colors([
			Color(0.2, 0.15, 0.1), Color(0.3, 0.2, 0.12), Color(0.45, 0.32, 0.19),
			Color(0.58, 0.45, 0.29), Color(0.25, 0.31, 0.12)
		]).with_values([22.0]),
		_recipe(GRAVEL, "gravel", 1.6, 0.04).with_colors([
			Color(0.45, 0.44, 0.43), Color(0.56, 0.53, 0.48), Color(0.66, 0.63, 0.58)
		]).with_values([28.0]),
		_recipe(ROCK, "rock", 6.0, 0.5).with_colors([
			Color(0.22, 0.2, 0.19), Color(0.38, 0.34, 0.31), Color(0.55, 0.49, 0.44)
		]),
	]


static func _plants() -> Array[SurfaceRecipe]:
	return [
		_recipe(HEDGE, "leaf_wall", 1.2, 0.05).with_colors([
			Color(0.07, 0.08, 0.04), Color(0.16, 0.22, 0.08), Color(0.25, 0.34, 0.13),
			Color(0.38, 0.46, 0.2)
		]).with_values([30.0, 0.5, 0.03]),
		_bark(BARK_OAK, Color(0.42, 0.37, 0.31), Color(0.17, 0.14, 0.11), 0.0, 0.022),
		_bark(BARK_SPRUCE, Color(0.41, 0.33, 0.27), Color(0.2, 0.14, 0.11), 1.0, 0.009),
		_bark(BARK_BEECH, Color(0.47, 0.46, 0.43), Color(0.55, 0.57, 0.5), 2.0, 0.004),
		_bark(BARK_BIRCH, Color(0.83, 0.81, 0.77), Color(0.13, 0.12, 0.11), 3.0, 0.004),
	]


static func _bark(
	id: StringName, face: Color, groove: Color, kind: float, depth: float
) -> SurfaceRecipe:
	return _recipe(id, "bark", 1.0, depth * 1.5).with_colors([face, groove]).with_values(
		[kind, depth]
	).with_resolution(512)
