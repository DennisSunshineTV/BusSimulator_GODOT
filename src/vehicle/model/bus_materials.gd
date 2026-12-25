class_name BusMaterials
extends RefCounted
## Materialien eines einzelnen Busses. Jeder Bus hat eigene, weil Lackierung und
## Leuchten je Fahrzeug verschieden sind.

const _LAMP_SHADER: Shader = preload("res://src/vehicle/model/lamp.gdshader")
const _INTERIOR_SHADER: Shader = preload("res://src/vehicle/model/interior.gdshader")
const _GLASS_SHADER: Shader = preload("res://src/vehicle/model/bus_glass.gdshader")

## Leuchtenfarbe: Scheibe, Licht.
const _LAMPS: Dictionary[StringName, Array] = {
	PartSet.HEADLIGHT: [Color(0.75, 0.78, 0.82), Color(1.0, 0.95, 0.88)],
	PartSet.HIGH_BEAM: [Color(0.75, 0.78, 0.82), Color(1.0, 0.97, 0.92)],
	PartSet.FOG_LIGHT: [Color(0.72, 0.75, 0.78), Color(1.0, 0.95, 0.88)],
	PartSet.DAYLIGHT: [Color(0.8, 0.82, 0.85), Color(0.92, 0.96, 1.0)],
	PartSet.TAIL: [Color(0.45, 0.012, 0.012), Color(1.0, 0.03, 0.02)],
	PartSet.BRAKE: [Color(0.42, 0.012, 0.012), Color(1.0, 0.04, 0.02)],
	PartSet.REVERSE: [Color(0.7, 0.72, 0.74), Color(1.0, 0.97, 0.92)],
	PartSet.INDICATOR_LEFT: [Color(0.85, 0.36, 0.03), Color(1.0, 0.42, 0.03)],
	PartSet.INDICATOR_RIGHT: [Color(0.85, 0.36, 0.03), Color(1.0, 0.42, 0.03)],
	PartSet.CEILING_LIGHT: [Color(0.9, 0.91, 0.9), Color(1.0, 0.97, 0.9)],
	PartSet.BUTTON: [Color(0.7, 0.03, 0.03), Color(1.0, 0.1, 0.05)],
}

## Kontrollleuchten im Fahrerplatz in der Reihenfolge ihrer Nummern im Shader.
enum Pilot {
	DOOR_1, DOOR_2, DOOR_3, DOOR_4, DOOR_5, ALL_DOORS, LOW_BEAM, CABIN_LIGHT, HAZARD, WIPER,
	KNEEL, PARKING, STOP_BRAKE, DRIVE, NEUTRAL, REVERSE, STOP_REQUEST, READY,
}

static var _noise: NoiseTexture2D

## Helligkeit je Kontrollleuchte.
var pilots: PackedFloat32Array = []

var display_content: Texture2D:
	set(value):
		display_content = value
		(of(PartSet.DISPLAY) as ShaderMaterial).set_shader_parameter(&"content", value)

var _materials: Dictionary[StringName, Material] = {}


static func create(spec: BusSpec) -> BusMaterials:
	var materials: BusMaterials = BusMaterials.new()
	materials.pilots.resize(24)
	materials._create(spec)
	return materials


func of(id: StringName) -> Material:
	assert(_materials.has(id), "Unbekanntes Busmaterial: %s" % id)
	return _materials[id]


func set_glow(id: StringName, glow: float) -> void:
	(of(id) as ShaderMaterial).set_shader_parameter(&"glow", glow)


## Helligkeit der Innenbeleuchtung, 0 bis 1.
func set_cabin_light(level: float) -> void:
	for id: StringName in [
		PartSet.PLASTIC, PartSet.SOFT, PartSet.FLOOR, PartSet.RAIL, PartSet.FABRIC
	] as Array[StringName]:
		(of(id) as ShaderMaterial).set_shader_parameter(&"cabin_light", level * 0.16)
	set_glow(PartSet.CEILING_LIGHT, level * 2.4)


## Schaltet eine Kontrollleuchte; wirksam nach [method apply_pilots].
func set_pilot(which: Pilot, is_lit: bool, level: float = 1.0) -> void:
	pilots[which] = 2.6 * level if is_lit else 0.0


func apply_pilots() -> void:
	(of(PartSet.PILOT) as ShaderMaterial).set_shader_parameter(&"levels", pilots)


## Wasser auf allen Scheiben und Stellung der Wischer.
func show_wipers(wipers: WiperDrive, rate: float, speed: float) -> void:
	for id: StringName in [PartSet.GLASS, PartSet.WINDSCREEN, PartSet.WIPED_GLASS] as Array[StringName]:
		var glass: ShaderMaterial = of(id)
		glass.set_shader_parameter(&"water", wipers.water)
		glass.set_shader_parameter(&"rate", rate)
		glass.set_shader_parameter(&"airflow", speed)
	(of(PartSet.WIPED_GLASS) as ShaderMaterial).set_shader_parameter(&"wiper_state", Vector4(
		wipers.progress, wipers.direction, wipers.parked_seconds, wipers.stroke_seconds
	))


## Bildschirme und Anzeigen dunkeln nachts ab, sonst blenden sie.
func set_screen_level(level: float) -> void:
	for id: StringName in [PartSet.CLUSTER, PartSet.SCREEN] as Array[StringName]:
		(of(id) as StandardMaterial3D).emission_energy_multiplier = 1.1 * level
	(of(PartSet.DISPLAY) as ShaderMaterial).set_shader_parameter(&"glow", 2.6 * level)
	# Bei Dunkelheit leuchten die Schaltersymbole.
	(of(PartSet.SYMBOL_LIT) as ShaderMaterial).set_shader_parameter(&"glow", 0.12 * (1.0 - level))


static func _shared_noise() -> NoiseTexture2D:
	if _noise == null:
		var source: FastNoiseLite = FastNoiseLite.new()
		source.frequency = 0.05
		source.fractal_octaves = 4
		_noise = NoiseTexture2D.new()
		_noise.noise = source
		_noise.width = 256
		_noise.height = 256
		_noise.seamless = true
		_noise.generate_mipmaps = true
	return _noise


func _create(spec: BusSpec) -> void:
	var paint: ShaderMaterial = _shader(PartSet.PAINT, preload("res://src/vehicle/model/bus_paint.gdshader"))
	paint.set_shader_parameter(&"paint", spec.paint)
	paint.set_shader_parameter(&"accent", spec.accent)
	paint.set_shader_parameter(&"bus_length", spec.length)
	paint.set_shader_parameter(&"roof", BodyShape.new(spec).roof)
	paint.set_shader_parameter(&"window_band", Vector2(spec.window_bottom, spec.window_top))
	if spec.id == BusSpec.Id.COACH:
		# Große Klappen vor den Kofferräumen.
		paint.set_shader_parameter(&"flaps", Vector2(1.22, 1.3))
	paint.set_shader_parameter(&"grime", _shared_noise())

	_shader(PartSet.GLASS, _GLASS_SHADER).set_shader_parameter(&"opacity", 0.5)
	_shader(PartSet.WINDSCREEN, _GLASS_SHADER).set_shader_parameter(&"opacity", 0.05)

	var wiped: ShaderMaterial = _shader(PartSet.WIPED_GLASS, _GLASS_SHADER)
	wiped.set_shader_parameter(&"opacity", 0.05)
	wiped.set_shader_parameter(&"has_wipers", true)
	wiped.set_shader_parameter(&"wiper", Vector4(
		WiperMesher.PIVOT_SIDE, BodyMesher.GLASS_OVERLAP - WiperMesher.PIVOT_DROP,
		WiperMesher.ARM, WiperMesher.HALF_BLADE
	))
	wiped.set_shader_parameter(
		&"wiper_angles", Vector2(WiperMesher.REST_ANGLE, WiperMesher.END_ANGLE)
	)

	_plain(PartSet.TRIM, 0.42, 0.0)
	var gloss: StandardMaterial3D = _plain(PartSet.GLOSS, 0.08, 0.0)
	gloss.metallic_specular = 0.6
	_plain(PartSet.CHROME, 0.16, 1.0)
	_shader(PartSet.LENS, preload("res://src/vehicle/model/lens.gdshader"))
	for id: StringName in [PartSet.SYMBOL, PartSet.SYMBOL_LIT] as Array[StringName]:
		_shader(id, preload("res://src/vehicle/symbols/symbol.gdshader")).set_shader_parameter(
			&"sheet", SymbolSheet.texture()
		)
	(of(PartSet.SYMBOL_LIT) as ShaderMaterial).set_shader_parameter(&"openness", 0.6)
	_shader(PartSet.PILOT, preload("res://src/vehicle/symbols/pilot.gdshader"))
	apply_pilots()
	_plain(PartSet.STEEL, 0.36, 0.45)
	_plain(PartSet.RUBBER, 0.88, 0.0)
	_plain(PartSet.REFLECTOR, 0.15, 0.0)

	_interior(PartSet.PLASTIC, 0.58, 0.0, 0.035, 0.0)
	_interior(PartSet.SOFT, 0.72, 0.0, 0.022, 0.0)
	(of(PartSet.PLASTIC) as ShaderMaterial).set_shader_parameter(&"relief", 0.00025)
	(of(PartSet.SOFT) as ShaderMaterial).set_shader_parameter(&"relief", 0.0004)
	_interior(PartSet.FLOOR, 0.7, 0.0, 0.0, 1.0)
	_interior(PartSet.RAIL, 0.3, 0.0, 0.0, 0.0)
	var fabric: ShaderMaterial = _shader(PartSet.FABRIC, preload("res://src/vehicle/model/moquette.gdshader"))
	fabric.set_shader_parameter(&"base", spec.accent.darkened(0.78).lerp(Color(0.1, 0.11, 0.13), 0.55))
	fabric.set_shader_parameter(&"accent", spec.accent)

	for id: StringName in _LAMPS:
		var lamp: ShaderMaterial = _shader(id, _LAMP_SHADER)
		lamp.set_shader_parameter(&"lens", _LAMPS[id][0])
		lamp.set_shader_parameter(&"light", _LAMPS[id][1])
	var display: ShaderMaterial = _shader(PartSet.DISPLAY, preload("res://src/vehicle/model/led_display.gdshader"))
	display.set_shader_parameter(&"dots", Vector2(BusDisplay.DOTS))
	for id: StringName in [PartSet.CLUSTER, PartSet.SCREEN] as Array[StringName]:
		var screen: StandardMaterial3D = _plain(id, 0.25, 0.0)
		screen.emission_enabled = true
		screen.emission = Color.BLACK
		screen.vertex_color_use_as_albedo = false
		screen.albedo_color = Color(0.01, 0.01, 0.012)


## Verknüpft einen Bildschirm mit seinem Bild.
func set_screen(id: StringName, texture: Texture2D) -> void:
	var screen: StandardMaterial3D = of(id) as StandardMaterial3D
	screen.emission = Color.WHITE
	screen.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	screen.emission_texture = texture
	screen.emission_energy_multiplier = 1.1


func _shader(id: StringName, shader: Shader) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.resource_name = id
	material.shader = shader
	_materials[id] = material
	return material


func _plain(id: StringName, roughness: float, metallic: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.resource_name = id
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = roughness
	material.metallic = metallic
	_materials[id] = material
	return material


func _interior(
	id: StringName, roughness: float, metallic: float, grain: float, speckle: float
) -> void:
	var material: ShaderMaterial = _shader(id, _INTERIOR_SHADER)
	material.set_shader_parameter(&"roughness", roughness)
	material.set_shader_parameter(&"metallic", metallic)
	material.set_shader_parameter(&"grain", grain)
	material.set_shader_parameter(&"speckle", speckle)
	material.set_shader_parameter(&"grain_noise", _shared_noise())
