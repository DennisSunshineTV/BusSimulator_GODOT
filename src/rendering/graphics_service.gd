extends Node
## Autoload [code]Graphics[/code]: wählt das Grafikprofil und wendet es an.
##
## Globale Renderer-Werte setzt dieser Dienst selbst. Szenenabhängige Teile
## (Environment, Sonne, Kamera) hören auf [signal profile_changed].

signal profile_changed(profile: GraphicsProfile)

enum Quality { LOW, MEDIUM, HIGH, ULTRA }

const _PROFILES: Array[GraphicsProfile] = [
	preload("res://config/graphics/low.tres"),
	preload("res://config/graphics/medium.tres"),
	preload("res://config/graphics/high.tres"),
	preload("res://config/graphics/ultra.tres"),
]
const _AO_BLUR_PASSES: int = 2
const _IL_BLUR_PASSES: int = 4
const _SS_FADE_FROM: float = 60.0
const _SS_FADE_TO: float = 250.0
const _SS_ADAPTIVE_TARGET: float = 0.5
const _MOON_SHADOW_SIZE: int = 4096

var profile: GraphicsProfile
var quality: Quality = Quality.HIGH

var _is_moonlit: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.changed.connect(_on_setting_changed)
	GameLog.info(
		"Grafik",
		"%s, %s" % [
			RenderingServer.get_video_adapter_name(),
			RenderingServer.get_current_rendering_driver_name(),
		]
	)
	_select_from_settings()


func profile_for(level: Quality) -> GraphicsProfile:
	return _PROFILES[level]


## Einstufung anhand des Grafikkartentyps, wenn der Spieler nichts festgelegt hat.
func detect_quality(adapter: RenderingDevice.DeviceType) -> Quality:
	match adapter:
		RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
			return Quality.HIGH
		RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU:
			return Quality.MEDIUM
		_:
			return Quality.LOW


func select_quality(level: Quality) -> void:
	# Index 0 der Einstellung bedeutet "Automatisch".
	Settings.change(SettingKeys.GRAPHICS_PROFILE, level + 1)


func select_next_quality() -> void:
	select_quality(((quality + 1) % Quality.size()) as Quality)


func _on_setting_changed(key: StringName, _value: Variant) -> void:
	match key:
		SettingKeys.GRAPHICS_PROFILE:
			_select_from_settings()
		SettingKeys.RENDER_SCALE:
			_apply_render_scale()


func _select_from_settings() -> void:
	var choice: int = Settings.get_int(SettingKeys.GRAPHICS_PROFILE)
	if choice == 0:
		quality = detect_quality(RenderingServer.get_video_adapter_type())
	else:
		quality = (choice - 1) as Quality
	profile = _PROFILES[quality]
	_apply_viewport()
	_apply_render_scale()
	_apply_renderer()
	GameLog.info("Grafik", "Profil: %s" % profile.display_name)
	profile_changed.emit(profile)


func _apply_viewport() -> void:
	var viewport: Viewport = get_viewport()
	viewport.scaling_3d_mode = profile.scaling_mode
	viewport.msaa_3d = profile.msaa
	viewport.screen_space_aa = profile.screen_space_aa
	viewport.anisotropic_filtering_level = profile.anisotropy
	viewport.mesh_lod_threshold = profile.mesh_lod_threshold
	viewport.positional_shadow_atlas_size = profile.positional_shadow_size


func _apply_render_scale() -> void:
	var user_scale: float = Settings.get_float(SettingKeys.RENDER_SCALE)
	get_viewport().scaling_3d_scale = profile.render_scale * user_scale


## Meldet, ob der Mond scheint statt der Sonne. Seinen schwachen Schatten genügt eine kleinere
## Karte.
func set_moonlit(is_moonlit: bool) -> void:
	if is_moonlit != _is_moonlit:
		_is_moonlit = is_moonlit
		_apply_shadow_size()


func _apply_shadow_size() -> void:
	var size: int = profile.directional_shadow_size
	RenderingServer.directional_shadow_atlas_set_size(
		mini(size, _MOON_SHADOW_SIZE) if _is_moonlit else size, false
	)


func _apply_renderer() -> void:
	_apply_shadow_size()
	RenderingServer.directional_soft_shadow_filter_set_quality(profile.shadow_filter)
	RenderingServer.positional_soft_shadow_filter_set_quality(profile.shadow_filter)
	RenderingServer.environment_set_ssao_quality(
		profile.ssao_quality,
		true,
		_SS_ADAPTIVE_TARGET,
		_AO_BLUR_PASSES,
		_SS_FADE_FROM,
		_SS_FADE_TO
	)
	RenderingServer.environment_set_ssil_quality(
		profile.ssil_quality,
		true,
		_SS_ADAPTIVE_TARGET,
		_IL_BLUR_PASSES,
		_SS_FADE_FROM,
		_SS_FADE_TO
	)
	RenderingServer.environment_set_ssr_half_size(profile.ssr_half_size)
	RenderingServer.gi_set_use_half_resolution(true)
	RenderingServer.environment_set_volumetric_fog_volume_size(
		profile.volumetric_fog_size, profile.volumetric_fog_depth
	)
