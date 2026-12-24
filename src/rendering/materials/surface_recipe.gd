class_name SurfaceRecipe
extends RefCounted
## Bauanleitung für eine nahtlos kachelbare PBR-Oberfläche: ein Programm unter
## [code]src/rendering/forge/surfaces[/code] mit seinen Werten.

const DIRECTORY: String = "res://src/rendering/forge/surfaces/"
const _MAX_VALUES: int = 24

var id: StringName
var program: String
## Kantenlänge der Textur in Pixeln, eine Zweierpotenz.
var resolution: int = 1024
## Kantenlänge einer Kachel in Metern.
var tile_size: float = 1.0
## Reichweite der Verdeckung in Metern, etwa die Tiefe der gröbsten Struktur.
var reach: float = 0.02
## Anteil, mit dem Vertiefungen auch die Farbe abdunkeln.
var cavity: float = 0.35
var seed_value: int = 1
## Bis zu 24 frei belegte Werte, im Programm als [code]settings.values[/code].
var values: PackedFloat32Array = []
## Freigestellte Textur: Deckung bleibt in den Mipmaps erhalten.
var is_cutout: bool = false
## Einzelteile für Programme, die nach Plan zeichnen (Zweige).
var parts: PackedFloat32Array = []


func _init(p_id: StringName, program_name: String, p_tile_size: float, p_reach: float) -> void:
	id = p_id
	program = DIRECTORY + program_name + ".glsl"
	tile_size = p_tile_size
	reach = p_reach
	seed_value = hash(String(p_id)) & 0xFFFF


## Hängt Farben (sRGB) als lineare Werte an; die vierte Zahl ist frei.
func with_colors(colors: Array[Color]) -> SurfaceRecipe:
	for color: Color in colors:
		var light: Color = color.srgb_to_linear()
		values.append_array([light.r, light.g, light.b, color.a])
	assert(values.size() <= _MAX_VALUES)
	return self


func with_values(numbers: PackedFloat32Array) -> SurfaceRecipe:
	values.append_array(numbers)
	assert(values.size() <= _MAX_VALUES)
	return self


## Halme je Kachelkante, Breite in Metern, Länge in Zellen und Anteil trockener Halme.
func with_turf(count: float, width: float, reach_cells: float, dry: float) -> SurfaceRecipe:
	for index: int in 4:
		values[16 + index] = [count, width, reach_cells, dry][index]
	return self


## Teileliste für ein freigestelltes Bild.
func with_parts(list: PackedFloat32Array) -> SurfaceRecipe:
	parts = list
	is_cutout = true
	return self


func with_resolution(pixels: int) -> SurfaceRecipe:
	resolution = pixels
	return self


func padded_values() -> PackedFloat32Array:
	var result: PackedFloat32Array = values.duplicate()
	result.resize(_MAX_VALUES)
	return result


## Eindeutige Beschreibung aller Größen, die das Ergebnis beeinflussen.
func fingerprint() -> String:
	return var_to_str([
		id, TextureForge.fingerprint(program), resolution, tile_size, reach, cavity, seed_value,
		values, is_cutout, hash(parts.to_byte_array())
	])
