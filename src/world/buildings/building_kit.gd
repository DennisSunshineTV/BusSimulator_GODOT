class_name BuildingKit
extends RefCounted
## Vorgefertigte Bauteile an Fassaden und auf Dächern. Jedes gibt es einmal; Kacheln speichern
## nur Lage und Farbe.
##
## Wandteile stehen im Ursprung an der Wand: x läuft an der Wand entlang, y nach oben, z nach
## außen. Läden, Blumenkästen und Geländer sind 1 m breit und werden gestreckt.

enum Part {
	SHUTTER_LOUVRE, SHUTTER_BOARD, FLOWERS_RED, FLOWERS_MIXED, FLOWERS_WHITE, RAIL_BARS,
	RAIL_BOARDS, RAIL_GLASS, WALL_LAMP, MAILBOX, PLANTER, DISH, ANTENNA, RIDGE_CAP, CHIMNEY_POT,
	CHIMNEY_HOOD, FLUE, VENT_PIPE, SNOW_GUARD, AWNING, BENCH
}

## So weit reicht eine ganz ausgefahrene Markise vor die Wand.
const AWNING_DEPTH: float = 1.9
const _FLAT: Array[Part] = [Part.SHUTTER_LOUVRE, Part.SHUTTER_BOARD]
const _FINE: Array[Part] = [
	Part.WALL_LAMP, Part.MAILBOX, Part.RIDGE_CAP, Part.CHIMNEY_POT, Part.VENT_PIPE, Part.SNOW_GUARD
]
const RIDGE_CAP_LENGTH: float = 0.36
const FLUE_HEIGHT: float = 1.4

const _SUMMER_SHADER: Shader = preload("res://src/world/buildings/summer_decor.gdshader")

## Nummern wie [enum Part].
var atlas: PartAtlas = PartAtlas.new()

var _canvas: PartCanvas
var _summer: SurfaceBuilder


func _init(materials: WorldMaterials) -> void:
	var summer: ShaderMaterial = ShaderMaterial.new()
	summer.shader = _SUMMER_SHADER
	for part: int in Part.size():
		var forms: Array[Dictionary] = []
		for is_coarse: bool in [false, true] as Array[bool]:
			_build(part as Part, is_coarse)
			var surfaces: Dictionary[ShaderMaterial, SurfaceBuilder] = _canvas.surfaces(materials)
			surfaces[summer] = _summer
			forms.append(surfaces)
		var role: PartAtlas.Role = PartAtlas.Role.FINE if part in _FINE else PartAtlas.Role.SOLID
		atlas.add(forms[0], PartAtlas.Role.FLAT if part in _FLAT else role, forms[1])
	atlas.finish()


func _build(part: Part, is_coarse: bool) -> void:
	_canvas = PartCanvas.new(Vector3.ZERO, is_coarse)
	_summer = _canvas.create_builder(true)
	_shape(part)


func _shape(part: Part) -> void:
	var facade: FacadeParts = FacadeParts.new(_canvas, _summer, part + 11)
	var roof: RoofParts = RoofParts.new(_canvas)
	match part:
		Part.SHUTTER_LOUVRE:
			facade.add_louvred_shutter()
		Part.SHUTTER_BOARD:
			facade.add_board_shutter()
		Part.FLOWERS_RED:
			facade.add_flower_box([Color(0.78, 0.07, 0.08), Color(0.7, 0.05, 0.1)])
		Part.FLOWERS_MIXED:
			facade.add_flower_box([Color(0.86, 0.36, 0.52), Color(0.45, 0.14, 0.55), Color(0.92, 0.9, 0.88)])
		Part.FLOWERS_WHITE:
			facade.add_flower_box([Color(0.92, 0.91, 0.88), Color(0.88, 0.7, 0.2)])
		Part.RAIL_BARS:
			facade.add_bar_railing()
		Part.RAIL_BOARDS:
			facade.add_board_railing()
		Part.RAIL_GLASS:
			facade.add_glass_railing()
		Part.WALL_LAMP:
			facade.add_wall_lamp()
		Part.MAILBOX:
			facade.add_mailbox()
		Part.PLANTER:
			facade.add_planter()
		Part.DISH:
			roof.add_dish()
		Part.ANTENNA:
			roof.add_antenna()
		Part.RIDGE_CAP:
			roof.add_ridge_cap()
		Part.CHIMNEY_POT:
			roof.add_chimney_pot()
		Part.CHIMNEY_HOOD:
			roof.add_chimney_hood()
		Part.FLUE:
			roof.add_flue()
		Part.VENT_PIPE:
			roof.add_vent_pipe()
		Part.SNOW_GUARD:
			roof.add_snow_guard()
		Part.AWNING:
			facade.add_awning()
		Part.BENCH:
			facade.add_bench()
