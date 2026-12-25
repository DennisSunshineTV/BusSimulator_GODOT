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
const FOLDS: StringName = &"folds"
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
const BLOCKS: StringName = &"blocks"
const WOOD: StringName = &"wood"
const STONE_WALL: StringName = &"stone_wall"
const HEDGE: StringName = &"hedge"
const BARK_OAK: StringName = &"bark_oak"
const BARK_SPRUCE: StringName = &"bark_spruce"
const BARK_BEECH: StringName = &"bark_beech"
const BARK_BIRCH: StringName = &"bark_birch"
const SPRIG_OAK: StringName = &"sprig_oak"
const SPRIG_BEECH: StringName = &"sprig_beech"
const SPRIG_BIRCH: StringName = &"sprig_birch"
const SPRIG_LINDEN: StringName = &"sprig_linden"
const SPRIG_FRUIT: StringName = &"sprig_fruit"
const SPRIG_BUSH: StringName = &"sprig_bush"
const SPRIG_FLOWERING: StringName = &"sprig_flowering"
const SPRIG_SPRUCE: StringName = &"sprig_spruce"
const SPRIG_THUJA: StringName = &"sprig_thuja"
## Bodenpflanzen in der Reihenfolge von [enum HerbPlan.Kind].
const HERBS: Array[StringName] = [
	&"herb_meadow", &"herb_lawn", &"herb_wheat", &"herb_daisy", &"herb_dandelion", &"herb_poppy",
	&"herb_fern", &"herb_sprout", &"herb_barley", &"herb_rapeseed", &"herb_pods", &"herb_maize",
	&"herb_beet", &"herb_potato",
]
## Endung der unbelaubten Fassung eines Laubzweigs.
const BARE: String = "_bare"


static func all() -> Array[SurfaceRecipe]:
	var list: Array[SurfaceRecipe] = []
	list.append_array(_paved())
	list.append_array(_walls())
	list.append_array(_roofs())
	list.append_array(_ground())
	list.append_array(_plants())
	list.append_array(_sprigs())
	list.append_array(_herbs())
	list.append(_recipe(FABRIC, "fabric", 0.4, 0.002).with_colors([
		Color(0.07, 0.11, 0.24), Color(0.17, 0.25, 0.46)
	]).with_resolution(512))
	list.append(_recipe(FOLDS, "folds", 0.55, 0.02).with_resolution(512))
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
			Color(0.5, 0.495, 0.48)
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
		# Trocken gestapelte Bims- und Betonsteine, 50 × 25 cm.
		_recipe(BLOCKS, "brick", 2.0, 0.012).with_colors([
			Color(0.6, 0.59, 0.57), Color(0.66, 0.65, 0.62), Color(0.56, 0.55, 0.54),
			Color(0.24, 0.23, 0.22)
		]).with_values([4.0, 8.0]),
		_recipe(WOOD, "boards", 2.0, 0.02).with_values([14.0]),
		# Basaltlava und Grauwacke, dazwischen einzelne Tuffsteine, wie in der Pellenz üblich.
		_recipe(STONE_WALL, "rubble", 2.8, 0.04).with_colors([
			Color(0.37, 0.37, 0.38), Color(0.44, 0.43, 0.42), Color(0.48, 0.45, 0.41),
			Color(0.57, 0.52, 0.44), Color(0.66, 0.64, 0.6)
		]).with_values([15.0, 8.0]),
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
			Color(0.19, 0.2, 0.11), Color(0.24, 0.32, 0.13), Color(0.33, 0.42, 0.18),
			Color(0.45, 0.53, 0.26), Color(0, 0, 0), Color(0.62, 0.58, 0.37)
		]).with_turf(19.0, 0.0095, 1.0, 0.1),
		_recipe(LAWN, "turf", 1.6, 0.015).with_colors([
			Color(0.2, 0.2, 0.12), Color(0.25, 0.31, 0.15), Color(0.33, 0.39, 0.2),
			Color(0.43, 0.48, 0.27), Color(0, 0, 0), Color(0.6, 0.55, 0.36)
		]).with_turf(26.0, 0.0055, 0.95, 0.06),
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
			Color(0.18, 0.145, 0.11), Color(0.28, 0.215, 0.155), Color(0.41, 0.32, 0.23),
			Color(0.55, 0.455, 0.335), Color(0.25, 0.29, 0.14)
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


## Zweige für Bäume und Sträucher; Laubgehölze zusätzlich im Winterzustand.
static func _sprigs() -> Array[SurfaceRecipe]:
	var oak: SprigPlan = SprigPlan.new()
	oak.leaf_shape = SprigPlan.Shape.LOBED
	oak.leaf_length = 0.125
	oak.leaf_slimness = 0.3
	oak.leaf_spacing = 0.05
	var beech: SprigPlan = SprigPlan.new()
	beech.leaf_length = 0.092
	beech.leaf_slimness = 0.3
	beech.leaf_spacing = 0.04
	beech.twig_angle = 0.72
	var birch: SprigPlan = SprigPlan.new()
	birch.size = 1.0
	birch.leaf_shape = SprigPlan.Shape.SERRATED
	birch.leaf_length = 0.062
	birch.leaf_slimness = 0.36
	birch.leaf_spacing = 0.027
	# Dünne Ruten hängen nebeneinander vom Ast herab.
	birch.stems = 7
	birch.spread = 0.1
	birch.foot_spread = 0.82
	birch.orders = 0
	birch.twig_angle = 0.45
	birch.twig_share = 0.62
	var linden: SprigPlan = SprigPlan.new()
	linden.leaf_shape = SprigPlan.Shape.HEART
	linden.leaf_length = 0.098
	linden.leaf_slimness = 0.4
	linden.leaf_spacing = 0.068
	var fruit: SprigPlan = SprigPlan.new()
	fruit.size = 0.9
	fruit.leaf_length = 0.08
	fruit.leaf_slimness = 0.27
	fruit.leaf_spacing = 0.034
	fruit.twig_spacing = 0.08
	var bush: SprigPlan = SprigPlan.new()
	bush.size = 0.8
	bush.stems = 3
	bush.leaf_length = 0.062
	bush.leaf_slimness = 0.31
	bush.leaf_spacing = 0.046
	var flowering: SprigPlan = SprigPlan.new()
	flowering.size = 0.7
	flowering.stems = 3
	flowering.leaf_length = 0.05
	flowering.leaf_slimness = 0.33
	flowering.leaf_spacing = 0.03
	flowering.blossoms = 0.2
	flowering.blossom_radius = 0.018
	var spruce: SprigPlan = SprigPlan.new()
	spruce.size = 1.1
	spruce.leaf_shape = SprigPlan.Shape.NEEDLES
	var thuja: SprigPlan = SprigPlan.new()
	thuja.size = 0.45
	thuja.leaf_shape = SprigPlan.Shape.SCALES
	var twig: Color = Color(0.36, 0.3, 0.24)
	var list: Array[SurfaceRecipe] = []
	list.append_array(_leafy(SPRIG_OAK, oak, Color(0.2, 0.27, 0.1), Color(0.35, 0.42, 0.17), twig))
	list.append_array(_leafy(SPRIG_BEECH, beech, Color(0.18, 0.28, 0.1), Color(0.33, 0.44, 0.17), twig))
	list.append_array(_leafy(
		SPRIG_BIRCH, birch, Color(0.25, 0.33, 0.13), Color(0.44, 0.52, 0.23), Color(0.3, 0.22, 0.18)
	))
	list.append_array(_leafy(SPRIG_LINDEN, linden, Color(0.21, 0.31, 0.11), Color(0.38, 0.49, 0.2), twig))
	list.append_array(_leafy(SPRIG_FRUIT, fruit, Color(0.22, 0.31, 0.12), Color(0.37, 0.46, 0.2), twig))
	list.append_array(_leafy(SPRIG_BUSH, bush, Color(0.2, 0.28, 0.1), Color(0.36, 0.43, 0.17), twig))
	list.append_array(_leafy(
		SPRIG_FLOWERING, flowering, Color(0.2, 0.29, 0.12), Color(0.34, 0.42, 0.18), twig
	))
	list.append(_sprig(
		SPRIG_SPRUCE, spruce, Color(0.18, 0.26, 0.14), Color(0.32, 0.42, 0.2), Color(0.33, 0.24, 0.18)
	))
	list.append(_sprig(
		SPRIG_THUJA, thuja, Color(0.18, 0.27, 0.11), Color(0.35, 0.44, 0.19), Color(0.36, 0.26, 0.17)
	))
	return list


static func _leafy(
	id: StringName, plan: SprigPlan, dark: Color, light: Color, twig: Color
) -> Array[SurfaceRecipe]:
	var green: SurfaceRecipe = _sprig(id, plan, dark, light, twig)
	plan.is_bare = true
	var bare: SurfaceRecipe = _sprig(StringName(id + BARE), plan, dark, light, twig)
	# Gleicher Wuchs in beiden Fassungen, damit sich im Herbst nur das Laub ändert.
	bare.seed_value = green.seed_value
	return [green, bare]


static func _sprig(
	id: StringName, plan: SprigPlan, dark: Color, light: Color, twig: Color
) -> SurfaceRecipe:
	var recipe: SurfaceRecipe = _recipe(id, "sprig", plan.size, 0.05).with_colors([
		dark, light, twig, Color(0.93, 0.9, 0.88)
	])
	recipe.cavity = 0.55
	return recipe.with_parts(plan.grow(hash(String(id).trim_suffix(BARE))))


## Gräser, Getreide, Blumen und Farn der Bodendecke.
static func _herbs() -> Array[SurfaceRecipe]:
	var blossoms: Dictionary[HerbPlan.Kind, Color] = {
		HerbPlan.Kind.DAISY: Color(0.95, 0.94, 0.9), HerbPlan.Kind.DANDELION: Color(0.96, 0.8, 0.12),
		HerbPlan.Kind.POPPY: Color(0.8, 0.14, 0.08), HerbPlan.Kind.RAPESEED: Color(0.97, 0.84, 0.05),
	}
	var list: Array[SurfaceRecipe] = []
	for number: int in HERBS.size():
		var kind: HerbPlan.Kind = number as HerbPlan.Kind
		var dark: Color = Color(0.2, 0.28, 0.1)
		var light: Color = Color(0.4, 0.48, 0.2)
		if kind == HerbPlan.Kind.FERN:
			dark = Color(0.17, 0.27, 0.08)
			light = Color(0.34, 0.45, 0.16)
		var plan: HerbPlan = HerbPlan.create(kind)
		var recipe: SurfaceRecipe = _recipe(HERBS[kind], "sprig", plan.size, 0.03).with_colors([
			dark, light, Color(0.36, 0.3, 0.2), blossoms.get(kind, Color.WHITE), Color(0.7, 0.6, 0.36)
		]).with_resolution(512)
		recipe.cavity = 0.4
		list.append(recipe.with_parts(plan.grow(hash(HERBS[kind]))))
	return list


static func _bark(
	id: StringName, face: Color, groove: Color, kind: float, depth: float
) -> SurfaceRecipe:
	return _recipe(id, "bark", 1.0, depth * 1.5).with_colors([face, groove]).with_values(
		[kind, depth]
	).with_resolution(512)
