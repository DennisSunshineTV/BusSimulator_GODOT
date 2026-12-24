class_name BuildingStyle
extends RefCounted
## Leitet Baustoffe, Farben und Maße eines Gebäudes aus seiner Art, seiner Lage im Ort und der
## unveränderlichen Zufallsbasis ab. Dasselbe Gebäude sieht immer gleich aus.

## Ebenen des Texturfelds im Fassaden-Shader.
enum Layer {
	PLASTER, BRICK, WOOD, CONCRETE, ROOF_TILES, STONE, FLAT_ROOF, SHEET_METAL, SLATE, PLAIN_TILES,
	BLOCKS
}
## Reihenfolge wie FRAMES in opening.gdshader.
enum Frame { WHITE, BROWN, DARK, CREAM, OAK, GREEN, GREY, RED }
## Alter Ortskern, Nachkriegssiedlung, Siebziger bis Neunziger, Neubaugebiet.
enum Era { OLD, POSTWAR, LATE, MODERN }
## Umrandung der Fenster: keine, Putzfasche oder Gewände aus Stein.
enum Surround { NONE, PAINTED, STONE }
enum Railing { BARS, BOARDS, GLASS, SOLID }
enum Porch { NONE, SLAB, GLASS, TILED }

const TILES: Array[Color] = [
	Color(0.25, 0.25, 0.27), Color(0.29, 0.29, 0.3), Color(0.33, 0.32, 0.32),
	Color(0.36, 0.25, 0.21), Color(0.42, 0.27, 0.22), Color(0.48, 0.31, 0.25),
	Color(0.32, 0.24, 0.2), Color(0.23, 0.24, 0.27),
]
## Naturrote und altbraune Biberschwänze.
const _CLAY_TILES: Array[Color] = [
	Color(0.46, 0.28, 0.21), Color(0.41, 0.26, 0.2), Color(0.37, 0.25, 0.2), Color(0.5, 0.31, 0.23),
]
const _PLASTERS: Array[Color] = [
	Color(0.85, 0.83, 0.78), Color(0.83, 0.79, 0.69), Color(0.77, 0.76, 0.73),
	Color(0.79, 0.72, 0.62), Color(0.72, 0.74, 0.71), Color(0.7, 0.68, 0.66),
]
## Moselschiefer aus Mayen; die Farbe steckt in der Textur.
const SLATE: Color = Color(1.0, 1.0, 1.0)
## Folie, Bitumen und Kies; a ist der Anteil der Kiesschüttung.
const _FLAT_ROOFS: Array[Color] = [
	Color(0.58, 0.59, 0.59, 0.0), Color(0.33, 0.33, 0.34, 0.0), Color(0.46, 0.46, 0.47, 1.0)
]
const _CLADDINGS: Array[Color] = [
	Color(0.72, 0.74, 0.75), Color(0.55, 0.58, 0.6), Color(0.8, 0.8, 0.77),
	Color(0.42, 0.48, 0.54), Color(0.6, 0.62, 0.56),
]
const WOODS: Array[Color] = [
	Color(0.36, 0.28, 0.21), Color(0.3, 0.24, 0.19), Color(0.42, 0.37, 0.31), Color(0.26, 0.21, 0.18),
]

var kind: WorldTypes.BuildingKind
var shape: WorldTypes.RoofShape
var era: Era = Era.POSTWAR
var wall_layer: Layer = Layer.PLASTER
var wall_color: Color = Color.WHITE
var gable_layer: Layer = Layer.PLASTER
var gable_color: Color = Color.WHITE
var roof_layer: Layer = Layer.ROOF_TILES
var roof_color: Color = Color.WHITE
var trim_color: Color = Color(0.86, 0.85, 0.82)
var frame: Frame = Frame.WHITE
var surround: Surround = Surround.NONE
var surround_color: Color = Color.WHITE
var railing: Railing = Railing.SOLID
var porch: Porch = Porch.NONE
var has_shutters: bool = false
var shutter_color: Color = Color.WHITE
var has_muntins: bool = false
var has_flower_boxes: bool = false
var has_timber_frame: bool = false
## Höhe des Sockels über dem Erdgeschossboden; ohne Sockel weit unter der Erde.
var plinth: float = 0.02
## 0: frisch gestrichen, 1: jahrzehntelang verwittert.
var weathering: float = 0.5
## Übliche Fenstergröße und Achsabstand.
var window: Vector2 = Vector2(1.25, 1.35)
var pitch: float = 2.7
var level_height: float = 2.8
var levels: int = 1
## Traufhöhe über dem Erdgeschossboden.
var eaves: float = 3.0
var slope: float = 0.8
var max_rise: float = 6.0
var eave_reach: float = 0.5
var verge_reach: float = 0.3
var has_chimney: bool = false
var has_solar: bool = false
var has_dormers: bool = false
var has_dish: bool = false
## Grundfläche in m².
var area: float = 0.0

var _random: RandomNumberGenerator = RandomNumberGenerator.new()


## [param centrality]: 1 an der Kirche, 0 am Ortsrand; siehe [method WorldIndex.centrality].
static func create(building: BuildingData, centrality: float = 0.0) -> BuildingStyle:
	var style: BuildingStyle = BuildingStyle.new()
	style._random.seed = building.variation
	style.kind = building.kind
	style.shape = building.roof
	style.levels = building.levels
	for index: int in building.footprint.size():
		style.area += building.footprint[index - 1].cross(building.footprint[index]) * 0.5
	style.area = absf(style.area)
	style._apply_common()
	match building.kind:
		WorldTypes.BuildingKind.HOUSE, WorldTypes.BuildingKind.APARTMENTS:
			DwellingStyle.apply(style, building, centrality)
		WorldTypes.BuildingKind.GARAGE, WorldTypes.BuildingKind.SHED:
			style._apply_outbuilding()
		WorldTypes.BuildingKind.FARM:
			style._apply_farm()
		WorldTypes.BuildingKind.INDUSTRIAL:
			style._apply_industrial()
		WorldTypes.BuildingKind.CHURCH:
			style._apply_church()
		WorldTypes.BuildingKind.CANOPY:
			style._apply_canopy()
		WorldTypes.BuildingKind.PUBLIC:
			style.level_height = 3.4
			style.eaves = style.levels * style.level_height + 0.4
	if style.shape == WorldTypes.RoofShape.FLAT:
		style.roof_layer = Layer.FLAT_ROOF
		var shares: Array[float] = [0.1, 0.5, 0.4]
		if building.kind == WorldTypes.BuildingKind.INDUSTRIAL:
			shares = [0.45, 0.35, 0.2]
		style.roof_color = _FLAT_ROOFS[style.weighted(shares)]
	return style


## Geneigtes Dach aus Ziegeln oder Schiefer, mit First, Rinnen und Ortgang.
func is_tiled() -> bool:
	return roof_layer in [Layer.ROOF_TILES, Layer.PLAIN_TILES, Layer.SLATE]


func chance(probability: float) -> bool:
	return _random.randf() < probability


func between(low: float, high: float) -> float:
	return _random.randf_range(low, high)


func pick(colors: Array[Color]) -> Color:
	var color: Color = colors[_random.randi_range(0, colors.size() - 1)]
	var shift: float = _random.randf_range(0.95, 1.04)
	return Color(color.r * shift, color.g * shift, color.b * shift)


## Zufallsentscheidung nach Gewichten; liefert die Stelle in der Liste.
func weighted(weights: Array[float]) -> int:
	var total: float = 0.0
	for weight: float in weights:
		total += weight
	var choice: float = _random.randf() * total
	for index: int in weights.size():
		choice -= weights[index]
		if choice < 0.0:
			return index
	return weights.size() - 1


func set_walls(layer: Layer, color: Color) -> void:
	wall_layer = layer
	wall_color = color
	gable_layer = layer
	gable_color = color


func set_pitch(from: float, to: float) -> void:
	slope = tan(deg_to_rad(between(from, to)))


func use_slate() -> void:
	roof_layer = Layer.SLATE
	roof_color = SLATE


func use_plain_tiles() -> void:
	roof_layer = Layer.PLAIN_TILES
	roof_color = pick(_CLAY_TILES)


func _apply_common() -> void:
	set_walls(Layer.PLASTER, pick(_PLASTERS))
	roof_color = pick(TILES)
	set_pitch(34.0, 46.0)
	eaves = levels * level_height + between(0.35, 0.7)
	trim_color = Color(0.7, 0.69, 0.66) if chance(0.45) else pick(WOODS)


func _apply_outbuilding() -> void:
	weathering = between(0.2, 0.9)
	level_height = 2.6
	levels = 1
	eaves = 2.6
	eave_reach = 0.2
	verge_reach = 0.15
	max_rise = 3.0
	plinth = -100.0
	frame = [Frame.WHITE, Frame.BROWN, Frame.DARK, Frame.GREY][weighted([5.0, 2.0, 2.0, 1.0])]
	if kind == WorldTypes.BuildingKind.SHED:
		set_walls(Layer.WOOD, pick(WOODS))
		frame = Frame.BROWN
		eaves = 2.2
	elif shape == WorldTypes.RoofShape.FLAT and chance(0.35):
		set_walls(Layer.CONCRETE, Color(0.92, 0.91, 0.89))


func _apply_farm() -> void:
	weathering = between(0.55, 1.0)
	level_height = 4.2
	levels = 1
	eaves = 4.4 if area > 120.0 else 3.2
	set_pitch(24.0, 42.0)
	max_rise = 5.5
	plinth = -100.0
	frame = [Frame.BROWN, Frame.GREEN, Frame.OAK, Frame.GREY, Frame.RED][weighted([4.0, 3.0, 2.0, 2.0, 1.0])]
	match weighted([0.14, 0.12, 0.74]):
		0:
			use_slate()
		1:
			use_plain_tiles()
	match weighted([0.4, 0.2, 0.2, 0.2]):
		0:
			set_walls(Layer.STONE, Color(0.95, 0.95, 0.95))
		1:
			set_walls(Layer.BRICK, Color(0.92, 0.9, 0.88))
		2:
			set_walls(Layer.WOOD, pick(WOODS))
	if chance(0.5):
		gable_layer = Layer.WOOD
		gable_color = pick(WOODS)


func _apply_industrial() -> void:
	weathering = between(0.2, 0.75)
	level_height = 3.6
	eaves = clampf(4.0 + sqrt(area) * 0.09, 4.5, 11.0)
	levels = clampi(int(eaves / level_height), 1, 3)
	set_pitch(8.0, 16.0)
	eave_reach = 0.15
	verge_reach = 0.1
	max_rise = 3.5
	if chance(0.75) or area > 700.0:
		set_walls(Layer.SHEET_METAL, pick(_CLADDINGS))
	roof_layer = Layer.SHEET_METAL
	roof_color = Color(0.5, 0.51, 0.52)
	frame = Frame.DARK


func _apply_church() -> void:
	weathering = 0.8
	shape = WorldTypes.RoofShape.GABLED
	levels = 1
	eaves = clampf(3.0 + sqrt(area) * 0.27, 3.6, 10.5)
	slope = tan(deg_to_rad(52.0))
	max_rise = 9.0
	eave_reach = 0.3
	verge_reach = 0.1
	plinth = -100.0
	frame = Frame.BROWN
	if area > 260.0 or chance(0.5):
		set_walls(Layer.STONE, Color(1.0, 0.97, 0.92))
	else:
		set_walls(Layer.PLASTER, Color(0.86, 0.84, 0.79))
	use_slate()


func _apply_canopy() -> void:
	shape = WorldTypes.RoofShape.FLAT
	eaves = 4.8 if area > 120.0 else 2.6
	plinth = -100.0
	set_walls(Layer.SHEET_METAL, Color(0.85, 0.85, 0.84))
