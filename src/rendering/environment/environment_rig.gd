class_name EnvironmentRig
extends Node3D
## Himmel, Sonne, Nebel und Bildnachbearbeitung einer Szene.
##
## Übernimmt das aktive Grafikprofil selbstständig. Sonnenstand: Norden ist -Z,
## Osten ist +X; der Azimut zählt von Norden im Uhrzeigersinn.

@export_range(-10.0, 90.0, 0.1, "degrees") var sun_elevation: float = 38.0:
	set(value):
		sun_elevation = value
		_update_sun()

@export_range(0.0, 360.0, 0.1, "degrees") var sun_azimuth: float = 215.0:
	set(value):
		sun_azimuth = value
		_update_sun()

@export_range(0.0, 8.0, 0.05) var sun_energy: float = 3.2:
	set(value):
		sun_energy = value
		_update_sun()

@onready var _world_environment: WorldEnvironment = $WorldEnvironment
@onready var _sun: DirectionalLight3D = $Sun
## Beleuchtet nur den Himmel. Dessen Shader schwächt das Sonnenlicht selbst ab und
## braucht deshalb die ungefilterte Sonne, unabhängig vom Licht in der Szene.
@onready var _sky_sun: DirectionalLight3D = $SkySun


func _ready() -> void:
	Graphics.profile_changed.connect(_apply_profile)
	_apply_profile(Graphics.profile)
	_update_sun()


## Richtung vom Boden zur Sonne für den angegebenen Sonnenstand.
static func direction_to_sun(elevation_degrees: float, azimuth_degrees: float) -> Vector3:
	var elevation: float = deg_to_rad(elevation_degrees)
	var azimuth: float = deg_to_rad(azimuth_degrees)
	return Vector3(
		sin(azimuth) * cos(elevation), sin(elevation), -cos(azimuth) * cos(elevation)
	)


func _update_sun() -> void:
	if not is_node_ready():
		return
	var to_sun: Vector3 = direction_to_sun(sun_elevation, sun_azimuth)
	var up: Vector3 = Vector3.FORWARD if absf(to_sun.y) > 0.999 else Vector3.UP
	_sun.basis = Basis.looking_at(-to_sun, up)
	_sun.light_color = Sunlight.color(sun_elevation)
	_sun.light_energy = sun_energy * Sunlight.intensity(sun_elevation)
	_sky_sun.basis = _sun.basis
	_sky_sun.light_energy = sun_energy
	_sun.shadow_enabled = _sun.light_energy > 0.001


## Umgebung für Nebenansichten wie Spiegel: gleicher Himmel, ohne teure Effekte und ohne
## Tonwertanpassung, denn die übernimmt das Hauptbild.
func create_plain_environment() -> Environment:
	var plain: Environment = _world_environment.environment.duplicate()
	plain.ssao_enabled = false
	plain.ssil_enabled = false
	plain.ssr_enabled = false
	plain.sdfgi_enabled = false
	plain.glow_enabled = false
	plain.volumetric_fog_enabled = false
	plain.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	return plain


func _apply_profile(profile: GraphicsProfile) -> void:
	var environment: Environment = _world_environment.environment
	environment.ssao_enabled = profile.ssao
	environment.ssil_enabled = profile.ssil
	environment.ssr_enabled = profile.ssr
	environment.ssr_max_steps = profile.ssr_max_steps
	environment.sdfgi_enabled = profile.sdfgi
	environment.glow_enabled = profile.glow
	environment.volumetric_fog_enabled = profile.volumetric_fog

	_sun.directional_shadow_max_distance = profile.directional_shadow_distance
	_sun.shadow_normal_bias = profile.shadow_normal_bias
	_sun.directional_shadow_blend_splits = (
		profile.shadow_filter >= RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
	)
	_sun.shadow_contact_shadows_allow = profile.contact_shadows
