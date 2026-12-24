class_name BuildingStyle
extends RefCounted
## Leitet Baustoffe, Farben und Maße eines Gebäudes aus seiner Art und der
## unveränderlichen Zufallsbasis ab. Dasselbe Gebäude sieht immer gleich aus.

## Ebenen des Texturfelds im Fassaden-Shader.
enum Layer {
	PLASTER, BRICK, WOOD, CONCRETE, ROOF_TILES, STONE, FLAT_ROOF, SHEET_METAL, SLATE, PLAIN_TILES
}
enum Frame { WHITE, BROWN, DARK }

const _PLASTERS: Array[Color] = [
	Color(0.88, 0.87, 0.83), Color(0.9, 0.88, 0.82), Color(0.86, 0.82, 0.72),
	Color(0.87, 0.81, 0.66), Color(0.8, 0.79, 0.76), Color(0.84, 0.75, 0.62),
	Color(0.78, 0.74, 0.68), Color(0.9, 0.89, 0.87), Color(0.82, 0.7, 0.6),
	Color(0.75, 0.77, 0.74), Color(0.89, 0.84, 0.74), Color(0.72, 0.7, 0.68),
]
const _TILES: Array[Color] = [
	Color(0.25, 0.25, 0.27), Color(0.29, 0.29, 0.3), Color(0.33, 0.32, 0.32),
	Color(0.36, 0.25, 0.21), Color(0.42, 0.27, 0.22), Color(0.48, 0.31, 0.25),
	Color(0.32, 0.24, 0.2), Color(0.23, 0.24, 0.27),
]
## Naturrote und altbraune Biberschwänze.
const _CLAY_TILES: Array[Color] = [
	Color(0.46, 0.28, 0.21), Color(0.41, 0.26, 0.2), Color(0.37, 0.25, 0.2), Color(0.5, 0.31, 0.23),
]
## Moselschiefer aus Mayen; die Farbe steckt in der Textur.
const _SLATE: Color = Color(1.0, 1.0, 1.0)
const _CLADDINGS: Array[Color] = [
	Color(0.72, 0.74, 0.75), Color(0.55, 0.58, 0.6), Color(0.8, 0.8, 0.77),
	Color(0.42, 0.48, 0.54), Color(0.6, 0.62, 0.56),
]
const _WOODS: Array[Color] = [
	Color(0.36, 0.28, 0.21), Color(0.3, 0.24, 0.19), Color(0.42, 0.37, 0.31), Color(0.26, 0.21, 0.18),
]

var kind: WorldTypes.BuildingKind
var shape: WorldTypes.RoofShape
var wall_layer: Layer = Layer.PLASTER
var wall_color: Color = Color.WHITE
var gable_layer: Layer = Layer.PLASTER
var gable_color: Color = Color.WHITE
var roof_layer: Layer = Layer.ROOF_TILES
var roof_color: Color = Color.WHITE
var trim_color: Color = Color(0.86, 0.85, 0.82)
var frame: Frame = Frame.WHITE
var has_plinth: bool = true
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
## Grundfläche in m².
var area: float = 0.0

var _random: RandomNumberGenerator = RandomNumberGenerator.new()


static func create(building: BuildingData) -> BuildingStyle:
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
			style._apply_dwelling()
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
		style.roof_color = Color(0.5, 0.49, 0.47)
	return style


## Geneigtes Dach aus Ziegeln oder Schiefer, mit First, Rinnen und Ortgang.
func is_tiled() -> bool:
	return roof_layer in [Layer.ROOF_TILES, Layer.PLAIN_TILES, Layer.SLATE]


func chance(probability: float) -> bool:
	return _random.randf() < probability


func between(low: float, high: float) -> float:
	return _random.randf_range(low, high)


func _pick(colors: Array[Color]) -> Color:
	var color: Color = colors[_random.randi_range(0, colors.size() - 1)]
	var shift: float = _random.randf_range(0.95, 1.04)
	return Color(color.r * shift, color.g * shift, color.b * shift)


func _apply_common() -> void:
	wall_color = _pick(_PLASTERS)
	roof_color = _pick(_TILES)
	slope = tan(deg_to_rad(_random.randf_range(34.0, 46.0)))
	eaves = levels * level_height + _random.randf_range(0.35, 0.7)
	var frame_choice: float = _random.randf()
	frame = Frame.WHITE if frame_choice < 0.72 else (Frame.BROWN if frame_choice < 0.85 else Frame.DARK)
	trim_color = Color(0.7, 0.69, 0.66) if chance(0.45) else _pick(_WOODS)
	gable_layer = wall_layer
	gable_color = wall_color


func _apply_dwelling() -> void:
	has_chimney = chance(0.85)
	has_solar = chance(0.22)
	has_dormers = levels <= 2 and chance(0.3)
	eave_reach = between(0.35, 0.65)
	verge_reach = between(0.15, 0.4)
	var choice: float = _random.randf()
	if choice < 0.07:
		wall_layer = Layer.BRICK
		wall_color = Color(0.94, 0.92, 0.9)
	elif choice < 0.17:
		# Bruchsteinhäuser aus dem Basalt der Umgebung.
		wall_layer = Layer.STONE
		wall_color = Color(0.95, 0.95, 0.95)
		has_plinth = false
	gable_layer = wall_layer
	gable_color = wall_color
	_choose_roof(0.3, 0.1)
	if chance(0.12):
		gable_layer = Layer.WOOD
		gable_color = _pick(_WOODS)
	elif roof_layer == Layer.SLATE and chance(0.3):
		# Verschieferter Giebel auf der Wetterseite.
		gable_layer = Layer.SLATE
		gable_color = _SLATE
	if kind == WorldTypes.BuildingKind.APARTMENTS:
		slope = tan(deg_to_rad(between(25.0, 38.0)))
		has_dormers = false


## Entlang der Mosel und in der Pellenz liegt auf jedem dritten Haus Schiefer.
func _choose_roof(slate_share: float, plain_share: float) -> void:
	var choice: float = _random.randf()
	if choice < slate_share:
		roof_layer = Layer.SLATE
		roof_color = _SLATE
	elif choice < slate_share + plain_share:
		roof_layer = Layer.PLAIN_TILES
		roof_color = _pick(_CLAY_TILES)


func _apply_outbuilding() -> void:
	level_height = 2.6
	levels = 1
	eaves = 2.6
	eave_reach = 0.2
	verge_reach = 0.15
	max_rise = 3.0
	has_plinth = false
	if kind == WorldTypes.BuildingKind.SHED:
		wall_layer = Layer.WOOD
		wall_color = _pick(_WOODS)
		eaves = 2.2
	elif shape == WorldTypes.RoofShape.FLAT and chance(0.35):
		wall_layer = Layer.CONCRETE
		wall_color = Color(0.92, 0.91, 0.89)
	gable_layer = wall_layer
	gable_color = wall_color


func _apply_farm() -> void:
	level_height = 4.2
	levels = 1
	eaves = 4.4 if area > 120.0 else 3.2
	slope = tan(deg_to_rad(between(24.0, 42.0)))
	max_rise = 5.5
	has_plinth = false
	_choose_roof(0.14, 0.12)
	var choice: float = _random.randf()
	if choice < 0.4:
		wall_layer = Layer.STONE
		wall_color = Color(0.95, 0.95, 0.95)
	elif choice < 0.6:
		wall_layer = Layer.BRICK
		wall_color = Color(0.92, 0.9, 0.88)
	elif choice < 0.8:
		wall_layer = Layer.WOOD
		wall_color = _pick(_WOODS)
	gable_layer = Layer.WOOD if chance(0.5) else wall_layer
	gable_color = _pick(_WOODS) if gable_layer == Layer.WOOD else wall_color


func _apply_industrial() -> void:
	level_height = 3.6
	eaves = clampf(4.0 + sqrt(area) * 0.09, 4.5, 11.0)
	levels = clampi(int(eaves / level_height), 1, 3)
	slope = tan(deg_to_rad(between(8.0, 16.0)))
	eave_reach = 0.15
	verge_reach = 0.1
	max_rise = 3.5
	has_plinth = true
	if chance(0.75) or area > 700.0:
		wall_layer = Layer.SHEET_METAL
		wall_color = _pick(_CLADDINGS)
	roof_layer = Layer.SHEET_METAL
	roof_color = Color(0.5, 0.51, 0.52)
	gable_layer = wall_layer
	gable_color = wall_color
	frame = Frame.DARK


func _apply_church() -> void:
	shape = WorldTypes.RoofShape.GABLED
	levels = 1
	eaves = clampf(3.0 + sqrt(area) * 0.27, 3.6, 10.5)
	slope = tan(deg_to_rad(52.0))
	max_rise = 9.0
	eave_reach = 0.3
	verge_reach = 0.1
	if area > 260.0 or chance(0.5):
		wall_layer = Layer.STONE
		wall_color = Color(1.0, 0.97, 0.92)
	else:
		wall_color = Color(0.89, 0.87, 0.82)
	gable_layer = wall_layer
	gable_color = wall_color
	roof_layer = Layer.SLATE
	roof_color = _SLATE
	has_plinth = false


func _apply_canopy() -> void:
	shape = WorldTypes.RoofShape.FLAT
	eaves = 4.8 if area > 120.0 else 2.6
	has_plinth = false
	wall_layer = Layer.SHEET_METAL
	wall_color = Color(0.85, 0.85, 0.84)
