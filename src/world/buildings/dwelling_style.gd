class_name DwellingStyle
extends RefCounted
## Gestaltet Wohnhäuser nach ihrer Bauzeit. Rund um die Kirche stehen alte Häuser aus Basalt und
## Schiefer, zum Rand hin werden sie jünger; Nachbarn stammen meist aus derselben Zeit.

## Kantenlänge eines Baugebiets.
const _DISTRICT: float = 170.0

const _OLD_PLASTERS: Array[Color] = [
	Color(0.82, 0.77, 0.64), Color(0.78, 0.69, 0.53), Color(0.77, 0.66, 0.57),
	Color(0.74, 0.74, 0.67), Color(0.85, 0.83, 0.77), Color(0.71, 0.69, 0.64),
	Color(0.8, 0.75, 0.7),
]
const _POSTWAR_PLASTERS: Array[Color] = [
	Color(0.85, 0.83, 0.77), Color(0.82, 0.79, 0.7), Color(0.77, 0.75, 0.71),
	Color(0.84, 0.77, 0.63), Color(0.8, 0.72, 0.62), Color(0.74, 0.76, 0.73),
	Color(0.79, 0.77, 0.66),
]
const _LATE_PLASTERS: Array[Color] = [
	Color(0.87, 0.86, 0.83), Color(0.85, 0.81, 0.73), Color(0.87, 0.79, 0.65),
	Color(0.84, 0.73, 0.59), Color(0.79, 0.79, 0.77), Color(0.86, 0.83, 0.7),
]
const _MODERN_PLASTERS: Array[Color] = [
	Color(0.88, 0.88, 0.87), Color(0.81, 0.81, 0.8), Color(0.72, 0.71, 0.68),
	Color(0.62, 0.61, 0.59), Color(0.85, 0.82, 0.77),
]
## Basaltlava und Tuffstein aus der Pellenz.
const _DRESSED_STONES: Array[Color] = [
	Color(0.42, 0.41, 0.41), Color(0.36, 0.36, 0.37), Color(0.62, 0.54, 0.42), Color(0.55, 0.5, 0.44),
]
const _SHUTTERS: Array[Color] = [
	Color(0.2, 0.3, 0.22), Color(0.33, 0.21, 0.14), Color(0.29, 0.36, 0.41), Color(0.42, 0.16, 0.13),
	Color(0.44, 0.31, 0.19), Color(0.75, 0.74, 0.7),
]


static func apply(style: BuildingStyle, building: BuildingData, centrality: float) -> void:
	style.era = _era_of(style, building, centrality)
	style.gable_layer = style.wall_layer
	style.has_dish = style.chance(0.3)
	match style.era:
		BuildingStyle.Era.OLD:
			_apply_old(style)
		BuildingStyle.Era.POSTWAR:
			_apply_postwar(style)
		BuildingStyle.Era.LATE:
			_apply_late(style)
		BuildingStyle.Era.MODERN:
			_apply_modern(style)
	style.eaves = style.levels * style.level_height + style.between(0.35, 0.6)
	if building.kind == WorldTypes.BuildingKind.APARTMENTS:
		_apply_apartments(style)


static func _era_of(
	style: BuildingStyle, building: BuildingData, centrality: float
) -> BuildingStyle.Era:
	var district: Vector2i = Vector2i((building.footprint[0] / _DISTRICT).floor())
	var shared: float = (hash(district) & 0xFFFF) / 65535.0
	var own: float = style.between(0.0, 1.0)
	var choice: float = shared if style.chance(0.62) else own
	var old: float = 0.03 + 0.6 * centrality
	var modern: float = 0.32 * (1.0 - centrality) * (1.0 - centrality)
	if choice < old:
		return BuildingStyle.Era.OLD
	if choice > 1.0 - modern:
		return BuildingStyle.Era.MODERN
	return BuildingStyle.Era.POSTWAR if choice < (old + 1.0 - modern) * 0.5 else BuildingStyle.Era.LATE


static func _apply_old(style: BuildingStyle) -> void:
	# Manches alte Haus ist frisch saniert.
	style.weathering = style.between(0.5, 1.0) if style.chance(0.72) else style.between(0.0, 0.3)
	style.level_height = 2.65
	style.set_pitch(42.0, 52.0)
	style.eave_reach = style.between(0.2, 0.4)
	style.verge_reach = style.between(0.08, 0.2)
	style.has_chimney = true
	style.has_solar = style.chance(0.06)
	style.has_dormers = style.levels <= 2 and style.chance(0.16)
	style.window = Vector2(style.between(0.92, 1.08), style.between(1.35, 1.6))
	style.pitch = style.between(2.1, 2.6)
	style.has_muntins = style.chance(0.6)
	style.plinth = style.between(0.1, 0.5)
	style.surround_color = style.pick(_DRESSED_STONES)
	match style.weighted([0.34, 0.09, 0.09, 0.48]):
		0:
			# Bruchsteinhäuser aus dem Basalt der Umgebung.
			style.set_walls(BuildingStyle.Layer.STONE, Color(0.95, 0.95, 0.95))
			style.surround = BuildingStyle.Surround.STONE
			style.plinth = -100.0
		1:
			style.set_walls(BuildingStyle.Layer.BRICK, Color(0.92, 0.9, 0.88))
			style.surround = BuildingStyle.Surround.STONE
		2:
			style.set_walls(BuildingStyle.Layer.PLASTER, Color(0.86, 0.83, 0.75))
			style.has_timber_frame = true
			style.shutter_color = style.pick(_SHUTTERS)
		_:
			style.set_walls(BuildingStyle.Layer.PLASTER, style.pick(_OLD_PLASTERS))
			style.surround = [
				BuildingStyle.Surround.STONE, BuildingStyle.Surround.PAINTED, BuildingStyle.Surround.NONE
			][style.weighted([0.55, 0.3, 0.15])]
	if style.surround == BuildingStyle.Surround.PAINTED:
		style.surround_color = _surround_tone(style)
	style.has_shutters = style.chance(0.5)
	style.shutter_color = style.pick(_SHUTTERS)
	style.has_flower_boxes = style.chance(0.3)
	match style.weighted([0.58, 0.17, 0.25]):
		0:
			style.use_slate()
			if style.chance(0.3):
				# Verschieferter Giebel auf der Wetterseite.
				style.gable_layer = BuildingStyle.Layer.SLATE
				style.gable_color = BuildingStyle.SLATE
		1:
			style.use_plain_tiles()
	style.frame = [
		BuildingStyle.Frame.WHITE, BuildingStyle.Frame.OAK, BuildingStyle.Frame.CREAM,
		BuildingStyle.Frame.GREEN, BuildingStyle.Frame.BROWN
	][style.weighted([0.55, 0.13, 0.14, 0.08, 0.1])]
	style.porch = BuildingStyle.Porch.TILED if style.chance(0.12) else BuildingStyle.Porch.NONE
	style.railing = BuildingStyle.Railing.BARS


static func _apply_postwar(style: BuildingStyle) -> void:
	style.weathering = style.between(0.2, 0.9)
	style.set_pitch(34.0, 48.0)
	style.eave_reach = style.between(0.35, 0.6)
	style.verge_reach = style.between(0.12, 0.3)
	style.has_chimney = true
	style.has_solar = style.chance(0.18)
	style.has_dormers = style.levels <= 2 and style.chance(0.3)
	style.window = Vector2(style.between(1.1, 1.4), style.between(1.25, 1.4))
	style.pitch = style.between(2.4, 3.0)
	style.has_muntins = style.chance(0.12)
	style.plinth = style.between(0.02, 0.35)
	style.set_walls(BuildingStyle.Layer.PLASTER, style.pick(_POSTWAR_PLASTERS))
	if style.chance(0.09):
		style.set_walls(BuildingStyle.Layer.BRICK, Color(0.94, 0.92, 0.9))
	elif style.chance(0.38):
		style.surround = BuildingStyle.Surround.PAINTED
		style.surround_color = _surround_tone(style)
	if style.chance(0.16):
		_clad_gable(style)
	if style.chance(0.16):
		style.use_slate()
	style.has_flower_boxes = style.chance(0.16)
	style.has_shutters = style.surround != BuildingStyle.Surround.NONE and style.chance(0.2)
	style.shutter_color = style.pick(_SHUTTERS)
	style.frame = [
		BuildingStyle.Frame.WHITE, BuildingStyle.Frame.BROWN, BuildingStyle.Frame.DARK
	][style.weighted([0.8, 0.14, 0.06])]
	style.porch = BuildingStyle.Porch.SLAB if style.chance(0.7) else BuildingStyle.Porch.GLASS
	style.railing = [
		BuildingStyle.Railing.BARS, BuildingStyle.Railing.SOLID, BuildingStyle.Railing.BOARDS
	][style.weighted([0.5, 0.3, 0.2])]


static func _apply_late(style: BuildingStyle) -> void:
	style.weathering = style.between(0.1, 0.6)
	style.set_pitch(30.0, 42.0)
	style.eave_reach = style.between(0.5, 0.85)
	style.verge_reach = style.between(0.3, 0.6)
	style.has_chimney = style.chance(0.9)
	style.has_solar = style.chance(0.26)
	style.has_dormers = style.levels <= 2 and style.chance(0.34)
	style.window = Vector2(style.between(1.2, 1.5), style.between(1.15, 1.35))
	style.pitch = style.between(2.6, 3.2)
	style.has_muntins = style.chance(0.24)
	style.plinth = style.between(0.0, 0.25)
	style.set_walls(BuildingStyle.Layer.PLASTER, style.pick(_LATE_PLASTERS))
	if style.chance(0.13):
		style.set_walls(BuildingStyle.Layer.BRICK, Color(0.94, 0.92, 0.9))
	elif style.chance(0.22):
		_clad_gable(style)
	style.trim_color = style.pick(BuildingStyle.WOODS)
	style.frame = [
		BuildingStyle.Frame.WHITE, BuildingStyle.Frame.BROWN, BuildingStyle.Frame.OAK
	][style.weighted([0.5, 0.36, 0.14])]
	style.has_flower_boxes = style.chance(0.22)
	style.porch = [
		BuildingStyle.Porch.TILED, BuildingStyle.Porch.GLASS, BuildingStyle.Porch.SLAB
	][style.weighted([0.45, 0.3, 0.25])]
	style.railing = [
		BuildingStyle.Railing.BOARDS, BuildingStyle.Railing.BARS, BuildingStyle.Railing.SOLID
	][style.weighted([0.55, 0.3, 0.15])]


static func _apply_modern(style: BuildingStyle) -> void:
	style.weathering = style.between(0.0, 0.2)
	style.set_pitch(22.0, 38.0)
	style.eave_reach = style.between(0.2, 0.5)
	style.verge_reach = style.between(0.05, 0.2)
	style.has_chimney = style.chance(0.4)
	style.has_solar = style.chance(0.5)
	style.has_dormers = false
	style.has_dish = false
	style.window = Vector2(style.between(1.1, 1.6), style.between(1.2, 1.45))
	style.pitch = style.between(2.7, 3.4)
	style.plinth = style.between(0.0, 0.15)
	style.set_walls(BuildingStyle.Layer.PLASTER, style.pick(_MODERN_PLASTERS))
	style.trim_color = Color(0.82, 0.82, 0.81) if style.chance(0.6) else Color(0.3, 0.3, 0.31)
	# Anthrazit überwiegt; Rot gibt es nur vereinzelt.
	style.roof_color = style.pick(
		[BuildingStyle.TILES[0], BuildingStyle.TILES[1], BuildingStyle.TILES[7]] as Array[Color]
		if style.chance(0.86) else BuildingStyle.TILES
	)
	style.frame = [
		BuildingStyle.Frame.DARK, BuildingStyle.Frame.WHITE, BuildingStyle.Frame.GREY
	][style.weighted([0.55, 0.36, 0.09])]
	style.porch = BuildingStyle.Porch.GLASS if style.chance(0.7) else BuildingStyle.Porch.SLAB
	style.railing = (
		BuildingStyle.Railing.GLASS if style.chance(0.5) else BuildingStyle.Railing.BARS
	)


static func _apply_apartments(style: BuildingStyle) -> void:
	style.set_pitch(25.0, 38.0)
	style.has_dormers = false
	style.has_shutters = false
	style.has_flower_boxes = false
	style.has_timber_frame = false
	style.pitch = style.between(2.6, 3.1)


static func _clad_gable(style: BuildingStyle) -> void:
	if style.chance(0.3):
		style.gable_layer = BuildingStyle.Layer.SLATE
		style.gable_color = BuildingStyle.SLATE
	else:
		style.gable_layer = BuildingStyle.Layer.WOOD
		style.gable_color = style.pick(BuildingStyle.WOODS)


## Faschen sind weiß oder deutlich dunkler als die Wand.
static func _surround_tone(style: BuildingStyle) -> Color:
	if style.chance(0.55) and style.wall_color.get_luminance() < 0.82:
		return Color(0.9, 0.89, 0.86)
	var wall: Color = style.wall_color
	return Color(wall.r * 0.78, wall.g * 0.74, wall.b * 0.68)
