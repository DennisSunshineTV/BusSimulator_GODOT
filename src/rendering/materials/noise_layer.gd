class_name NoiseLayer
extends RefCounted
## Eine Rauschebene eines [SurfaceRecipe].

var noise: FastNoiseLite = FastNoiseLite.new()
## Beitrag zum Höhenrelief (Normalen, Verdeckung, Rauheit). Negativ kehrt um.
var height_weight: float = 0.0
## Beitrag zur Position im Farbverlauf.
var tint_weight: float = 0.0


## [param features_per_tile]: ungefähre Zahl der Strukturen entlang einer Kachelkante.
static func fractal(
	features_per_tile: float, octaves: int, p_height: float, p_tint: float
) -> NoiseLayer:
	var layer: NoiseLayer = _create(features_per_tile, p_height, p_tint)
	layer.noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	layer.noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	layer.noise.fractal_octaves = octaves
	return layer


## Zellen mit je einem zufälligen Wert, z. B. verschiedenfarbige Splittkörner.
static func cells(features_per_tile: float, p_height: float, p_tint: float) -> NoiseLayer:
	var layer: NoiseLayer = _create(features_per_tile, p_height, p_tint)
	_make_cellular(layer, FastNoiseLite.RETURN_CELL_VALUE)
	return layer


## Abstand zum Zellrand: rundliche Körner mit Fugen dazwischen.
static func grains(features_per_tile: float, p_height: float, p_tint: float) -> NoiseLayer:
	var layer: NoiseLayer = _create(features_per_tile, p_height, p_tint)
	_make_cellular(layer, FastNoiseLite.RETURN_DISTANCE2_SUB)
	return layer


## Mit gleichem [param seed_value] liegen Zellen und Körner deckungsgleich.
func with_seed(seed_value: int) -> NoiseLayer:
	noise.seed = seed_value
	return self


static func _create(features_per_tile: float, p_height: float, p_tint: float) -> NoiseLayer:
	var layer: NoiseLayer = NoiseLayer.new()
	# Bezogen auf eine Kachel; die Umrechnung auf Pixel macht der Generator.
	layer.noise.frequency = features_per_tile
	layer.height_weight = p_height
	layer.tint_weight = p_tint
	return layer


static func _make_cellular(layer: NoiseLayer, type: FastNoiseLite.CellularReturnType) -> void:
	layer.noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	layer.noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	layer.noise.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	layer.noise.cellular_return_type = type
