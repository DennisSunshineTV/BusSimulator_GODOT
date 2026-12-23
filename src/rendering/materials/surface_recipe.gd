class_name SurfaceRecipe
extends RefCounted
## Bauanleitung für eine nahtlos kachelbare PBR-Oberfläche.

var id: StringName
## Kantenlänge der Textur in Pixeln.
var resolution: int = 512
## Kantenlänge einer Kachel in Metern.
var tile_size: float = 1.0
## Höhenunterschied zwischen tiefstem und höchstem Punkt in Metern.
var relief: float = 0.002
## Farbverlauf, abgetastet mit der Summe der Farbbeiträge aller Ebenen.
var palette: Gradient = Gradient.new()
var roughness_low: float = 0.9
var roughness_high: float = 0.8
## Abdunklung der Vertiefungen (0 = keine).
var cavity: float = 0.5
var layers: Array[NoiseLayer] = []
var pattern: SurfacePattern


func _init(p_id: StringName) -> void:
	id = p_id


func set_palette(colors: PackedColorArray) -> void:
	var offsets: PackedFloat32Array = []
	for index: int in colors.size():
		offsets.append(index / maxf(1.0, colors.size() - 1.0))
	palette.offsets = offsets
	palette.colors = colors


## Eindeutige Beschreibung aller Parameter, die das Ergebnis beeinflussen.
func fingerprint() -> String:
	var parts: Array = [
		id, resolution, tile_size, relief, palette.offsets, palette.colors,
		roughness_low, roughness_high, cavity
	]
	for layer: NoiseLayer in layers:
		parts.append_array([
			layer.height_weight, layer.tint_weight, layer.noise.seed, layer.noise.frequency,
			layer.noise.noise_type, layer.noise.fractal_type, layer.noise.fractal_octaves,
			layer.noise.cellular_distance_function, layer.noise.cellular_return_type
		])
	if pattern != null:
		parts.append_array(pattern.fingerprint())
	return var_to_str(parts)
