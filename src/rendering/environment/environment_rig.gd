class_name EnvironmentRig
extends Node3D
## Himmel, Licht, Nebel und Bildnachbearbeitung einer Szene.
##
## Folgt dem Autoload [code]Atmosphere[/code] und dem aktiven Grafikprofil selbstständig.
## Norden ist -Z, Osten ist +X; der Azimut zählt von Norden im Uhrzeigersinn.

const _SKY_SHADER: Shader = preload("res://src/rendering/sky/sky.gdshader")
## Helligkeit einer weißen Fläche in senkrechter Sonne außerhalb der Atmosphäre.
const _SUN_ENERGY: float = 3.7
const _MOON_ENERGY: float = 0.085
const _MOON_COLOR: Color = Color(0.74, 0.84, 1.0)
const _AIR_GLOW: Vector3 = Vector3(0.0026, 0.0034, 0.0055)
## Streulicht der Ortschaften an tiefen Wolken bei Nacht.
const _TOWN_GLOW: Vector3 = Vector3(0.0075, 0.0055, 0.0035)
const _CAMERA_HEIGHT: float = 200.0
## Abstand der aufwendigen Lichtberechnung; dazwischen wird weich nachgeführt.
const _SAMPLE_SECONDS: float = 0.12
const _FOLLOW_RATE: float = 1.6
## So weit gleicht das Auge die Farbe des Tageslichts aus; Abendlicht bleibt warm, aber nicht einfarbig.
const _COLOR_ADAPTATION: float = 0.32
## Unter dieser Himmelshelligkeit beginnt die Dämmerung, an die sich das Auge gewöhnt.
const _TWILIGHT_LEVEL: float = 0.15
## Schatten in den Spiegeln: zwei Karten bis zu dieser Entfernung, die erste für den Bus selbst.
const _MIRROR_SHADOW_DISTANCE: float = 110.0
const _MIRROR_SHADOW_SPLIT: float = 0.24
## Mehr Schattenauflösung ist in den kleinen Spiegelbildern nicht zu sehen.
const _MIRROR_SHADOW_SIZE: int = 4096

## Trübung, in der Lichtkegel nachts sichtbar werden.
const _LAMP_HAZE: float = 0.00012

## Mittlere Leuchtdichte des Himmels über der Szene.
var ambient: Vector3 = Vector3.ONE
## Stärke des direkten Sonnenlichts in der Szene.
var sunshine: float = 1.0

@onready var _world_environment: WorldEnvironment = $WorldEnvironment
@onready var _sun: DirectionalLight3D = $Sun

var _sky: ShaderMaterial = ShaderMaterial.new()
var _environment: Environment
## Umgebungen der Spiegel; sie folgen Nebel und Himmel des Hauptbilds.
var _plain: Array[Environment] = []
## Zweite Sonne für die Spiegel: gleiches Licht, aber halb so viele Schattenkarten.
var _mirror_sun: DirectionalLight3D
## Dunkle Lichter, die sich mit [member _mirror_sun] die Schattenkarte teilen.
var _mirror_fillers: Array[DirectionalLight3D] = []
var _precipitation: Precipitation = Precipitation.new()
var _cloud_shadows: CloudShadows = CloudShadows.new()
var _age: float = INF
var _cloud_gap: float = 1.0
var _wanted_gap: float = 1.0
var _clear_ambient: Vector3 = Vector3.ONE
var _sun_transmittance: Vector3 = Vector3.ONE
var _twilight_gain: float = 1.0
var _to_sun: Vector3 = Vector3.UP
var _to_moon: Vector3 = Vector3.UP


func _ready() -> void:
	_environment = _world_environment.environment
	_sky.shader = _SKY_SHADER
	var field: CloudField = CloudField.shared()
	_sky.set_shader_parameter(&"cloud_shape", field.shape)
	_sky.set_shader_parameter(&"cloud_detail", field.detail)
	_environment.sky.sky_material = _sky
	_sun.layers = RenderLayers.SUN
	_mirror_sun = _sun.duplicate()
	_mirror_sun.layers = RenderLayers.MIRROR
	_mirror_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_mirror_sun.directional_shadow_split_1 = _MIRROR_SHADOW_SPLIT
	_mirror_sun.light_angular_distance = 0.0
	add_child(_mirror_sun)
	add_child(_precipitation)
	add_child(_cloud_shadows)
	Graphics.profile_changed.connect(_apply_profile)
	_apply_profile(Graphics.profile)
	refresh()


## Richtung vom Boden zu einem Gestirn.
static func direction_to_sun(elevation_degrees: float, azimuth_degrees: float) -> Vector3:
	var elevation: float = deg_to_rad(elevation_degrees)
	var azimuth: float = deg_to_rad(azimuth_degrees)
	return Vector3(
		sin(azimuth) * cos(elevation), sin(elevation), -cos(azimuth) * cos(elevation)
	)


## Hält Niederschlag aus einem Raum heraus, etwa dem Inneren eines Busses.
func add_shelter(node: Node3D, box: AABB) -> void:
	_precipitation.add_shelter(node, box)


## Übernimmt Zeit und Wetter sofort, ohne weiches Nachführen.
func refresh() -> void:
	_age = INF
	_update(0.0)
	_cloud_gap = _wanted_gap
	_update(0.0)


func _process(delta: float) -> void:
	_update(delta)


func _update(delta: float) -> void:
	var sun: Vector2 = SolarPosition.sun(Atmosphere.day, Atmosphere.hours)
	var moon: Vector2 = SolarPosition.moon(Atmosphere.day, Atmosphere.hours)
	_to_sun = direction_to_sun(sun.x, sun.y)
	_to_moon = direction_to_sun(moon.x, moon.y)
	_age += delta
	if _age >= _SAMPLE_SECONDS:
		_age = 0.0
		_sample_light()
	_cloud_gap = lerpf(_cloud_gap, _wanted_gap, 1.0 - exp(-_FOLLOW_RATE * delta))
	_apply_light()


func _turbidity() -> float:
	return lerpf(1.7, 4.0, smoothstep(20000.0, 5000.0, Atmosphere.weather.visibility))


func _sample_light() -> void:
	var weather: Weather = Atmosphere.weather
	var turbidity: float = _turbidity()
	_clear_ambient = Scattering.ambient(_to_sun, turbidity) * _SUN_ENERGY * PI
	var overcast: float = smoothstep(0.35, 1.0, weather.cloud_cover)
	_twilight_gain = _twilight_gain_for(_luminance(_clear_ambient) * lerpf(1.0, 0.4, overcast))
	_clear_ambient *= _twilight_gain
	_sun_transmittance = (
		Scattering.transmittance(_CAMERA_HEIGHT, _to_sun.y, turbidity) * _twilight_gain
	)
	var camera: Camera3D = get_viewport().get_camera_3d()
	var place: Vector3 = camera.global_position if camera != null else Vector3.ZERO
	var source: Vector3 = _to_sun if _to_sun.y > -0.01 else _to_moon
	_wanted_gap = CloudField.shared().transmittance(
		Vector2(place.x, place.z), source, weather.cloud_cover, weather.cloud_depth,
		Atmosphere.cloud_drift
	)


func _moon_share() -> float:
	var phase: float = SolarPosition.moon_phase(Atmosphere.day, Atmosphere.hours)
	var lit: float = 0.5 - 0.5 * cos(TAU * phase)
	return lit * smoothstep(-0.02, 0.12, _to_moon.y) * smoothstep(0.0, -0.1, _to_sun.y)


func _apply_light() -> void:
	var weather: Weather = Atmosphere.weather
	var haze: float = weather.extinction()
	var is_day: bool = _to_sun.y > -0.012
	var source: Vector3 = _to_sun if is_day else _to_moon
	var haze_gap: float = exp(-haze * weather.haze_height * 0.8 / maxf(source.y, 0.05))
	var moon: float = _moon_share()

	# Licht aus klarem Himmel, über Wolken und unter ihnen.
	var disc: float = smoothstep(-0.0095, 0.0047, _to_sun.y)
	var above: Vector3 = _sun_transmittance * _SUN_ENERGY * maxf(_to_sun.y + 0.01, 0.0)
	var moon_color: Vector3 = Vector3(_MOON_COLOR.r, _MOON_COLOR.g, _MOON_COLOR.b)
	var night: Vector3 = _AIR_GLOW + moon_color * _MOON_ENERGY * moon * 0.1
	var clear: Vector3 = _clear_ambient + night
	var passing: float = lerpf(0.34, 0.13, weather.cloud_depth)
	var below: Vector3 = (
		(above + moon_color * _MOON_ENERGY * moon * maxf(_to_moon.y, 0.0)) * passing + clear * 0.4
		+ _TOWN_GLOW * Atmosphere.lamp_level()
	)
	# Wolken streuen neutral; das warme Sonnenlicht gleicht sich mit dem blauen Himmel aus.
	below = below.lerp(Vector3(0.95, 1.0, 1.07) * _luminance(below), 0.6)
	ambient = clear.lerp(below, smoothstep(0.35, 1.0, weather.cloud_cover))

	var color: Vector3 = _sun_transmittance if is_day else moon_color
	var strongest: float = maxf(color.x, maxf(color.y, color.z))
	var energy: float = (_SUN_ENERGY * strongest * disc) if is_day else _MOON_ENERGY * moon
	# Ganz erlischt die Sonne nicht: Vielleicht scheint sie anderswo auf die Landschaft.
	var gap: float = maxf(_cloud_gap, 0.02)
	energy *= gap * haze_gap
	color /= maxf(strongest, 1e-6)
	sunshine = energy
	var up: Vector3 = Vector3.FORWARD if absf(source.y) > 0.999 else Vector3.UP
	var camera: Camera3D = get_viewport().get_camera_3d()
	_cloud_shadows.update(
		source, weather, Atmosphere.cloud_drift,
		camera.global_position if camera != null else Vector3.ZERO, gap,
		_luminance(color) * energy / gap / maxf(_luminance(ambient), 1e-4)
	)
	var balance: Vector3 = _color_balance(ambient + color * energy * 0.4)
	var tint: Vector3 = color * balance
	var tint_peak: float = maxf(tint.x, maxf(tint.y, tint.z))
	var place: Basis = Basis.looking_at(-source, up)
	var sun_color: Color = Color(tint.x / tint_peak, tint.y / tint_peak, tint.z / tint_peak).linear_to_srgb()
	for sun: DirectionalLight3D in [_sun, _mirror_sun] as Array[DirectionalLight3D]:
		sun.basis = place
		sun.light_color = sun_color
		sun.light_energy = energy * tint_peak
		sun.visible = energy > 0.0004
	# Hinter dünnen Wolken wird die Lichtquelle größer und die Schatten weicher. Weiche Halbschatten
	# sind aufwendig; im Mondlicht und in den Spiegeln sieht man sie nicht.
	_sun.light_angular_distance = lerpf(2.5, 0.53, _cloud_gap) if is_day else 0.0
	Graphics.set_moonlit(not is_day)

	var received: Vector3 = ambient + color * energy * maxf(source.y, 0.0)
	_sky.set_shader_parameter(&"balance", balance)
	_apply_sky(clear, below, received, moon)
	_apply_fog(received * balance, ambient * balance, haze)
	_precipitation.set_light(ambient * balance, tint * energy, source)
	# Auch bei tiefer Sonne stehen Wände in vollem Licht.
	var brightness: float = _luminance(ambient) + energy * (0.3 + 0.7 * maxf(source.y, 0.0)) * _usual_gap() / gap
	_environment.tonemap_exposure = clampf(_exposure_for(brightness), 0.85, 3.8)


## Lichtdurchlass, auf den sich das Auge einstellt: halb der Ort der Kamera, halb die Umgebung, denn
## im Blickfeld liegen besonnte und beschattete Flächen zugleich.
func _usual_gap() -> float:
	var region: float = lerpf(1.0, 0.0, smoothstep(0.1, 1.0, Atmosphere.weather.cloud_cover))
	return lerpf(_cloud_gap, region, 0.5)


## In der Dämmerung schwindet das Tageslicht auf ein Tausendstel, dem Auge kommt es nur etwas dunkler
## vor. Verstärkt wird das Tageslicht statt der Belichtung, damit Lampen ihre Wirkung behalten.
static func _twilight_gain_for(level: float) -> float:
	var depth: float = clampf(log(_TWILIGHT_LEVEL / maxf(level, 1e-9)), 0.0, 6.8)
	return exp(depth * (0.92 - 0.035 * depth))


## Das Auge gleicht trübes Wetter fast ganz aus, die Nacht nur zum Teil.
static func _exposure_for(brightness: float) -> float:
	const NOON: float = 3.1
	const DUSK: float = 0.45
	var by_day: float = 1.08 * pow(NOON / maxf(brightness, DUSK), 0.62)
	return by_day * pow(DUSK / clampf(brightness, 0.0005, DUSK), 0.015)


## Weißabgleich für [param light]; erhält dessen Helligkeit. Nachts bleibt die Farbe, wie sie ist.
func _color_balance(light: Vector3) -> Vector3:
	var share: float = _COLOR_ADAPTATION * smoothstep(-0.03, 0.02, _to_sun.y)
	var level: float = maxf(_luminance(light), 1e-5)
	var wanted: Vector3 = Vector3(
		pow(level / maxf(light.x, 1e-5), share), pow(level / maxf(light.y, 1e-5), share),
		pow(level / maxf(light.z, 1e-5), share)
	)
	return wanted * level / maxf(_luminance(wanted * light), 1e-5)


static func _luminance(color: Vector3) -> float:
	return color.dot(Vector3(0.2126, 0.7152, 0.0722))


func _apply_sky(clear: Vector3, below: Vector3, received: Vector3, moon: float) -> void:
	var weather: Weather = Atmosphere.weather
	_sky.set_shader_parameter(&"sun_direction", _to_sun)
	_sky.set_shader_parameter(&"moon_direction", _to_moon)
	_sky.set_shader_parameter(&"sun_light", _SUN_ENERGY * PI * _twilight_gain)
	_sky.set_shader_parameter(&"twilight", 1.0 - 1.0 / _twilight_gain)
	_sky.set_shader_parameter(&"moon_light", _MOON_ENERGY * PI * moon)
	_sky.set_shader_parameter(&"turbidity", _turbidity())
	_sky.set_shader_parameter(&"air_glow", _AIR_GLOW)
	_sky.set_shader_parameter(
		&"star_frame", SolarPosition.star_frame(Atmosphere.day, Atmosphere.hours)
	)
	_sky.set_shader_parameter(&"cloud_cover", weather.cloud_cover)
	_sky.set_shader_parameter(&"cloud_depth", weather.cloud_depth)
	_sky.set_shader_parameter(&"cloud_drift", Atmosphere.cloud_drift)
	# In Wolkenhöhe geht die Sonne später unter als am Boden.
	var lit_by_sun: bool = _to_sun.y > -0.045
	var high: Vector3 = (
		Scattering.transmittance(2200.0, _to_sun.y, _turbidity()) * _SUN_ENERGY * PI * _twilight_gain
	)
	var moonlight: Vector3 = Vector3(0.74, 0.84, 1.0) * _MOON_ENERGY * PI * moon
	_sky.set_shader_parameter(&"cloud_light_direction", _to_sun if lit_by_sun else _to_moon)
	_sky.set_shader_parameter(&"cloud_light", high if lit_by_sun else moonlight)
	_sky.set_shader_parameter(&"cloud_ambient", clear)
	_sky.set_shader_parameter(&"cloud_floor", below)
	var albedo: Vector3 = Vector3(0.1, 0.11, 0.07).lerp(Vector3.ONE * 0.6, Atmosphere.ground.snow)
	_sky.set_shader_parameter(&"ground_color", received * albedo * _color_balance(received))
	_sky.set_shader_parameter(&"fog_height", weather.haze_height)


func _apply_fog(received: Vector3, shade: Vector3, haze: float) -> void:
	var weather: Weather = Atmosphere.weather
	var thick: float = smoothstep(0.0004, 0.004, haze)
	var fog: Vector3 = received.lerp(shade, 0.35) * lerpf(0.8, 0.95, thick)
	var density: float = haze
	if _environment.volumetric_fog_enabled:
		# Im Nahbereich übernimmt der räumliche Nebel einen Teil der Trübung. Nachts bleibt immer etwas
		# Dunst, in dem die Lichtkegel zu sehen sind.
		_environment.volumetric_fog_density = maxf(_LAMP_HAZE * Atmosphere.lamp_level(), haze * 0.4)
		_environment.volumetric_fog_ambient_inject = lerpf(0.3, 1.0, thick)
		# Dichter Nebel steht auch vor dem Himmel, sonst hebt sich die ferne Landschaft hell davon ab.
		_environment.volumetric_fog_sky_affect = thick
		density *= lerpf(1.0, 0.62, thick)
	for target: Environment in [_environment] + _plain:
		target.fog_density = density if target == _environment else haze
		target.fog_light_color = Color(fog.x, fog.y, fog.z).linear_to_srgb()
		target.fog_aerial_perspective = lerpf(0.75, 0.0, thick)
		target.fog_sun_scatter = lerpf(0.08, 0.0, thick)
	_sky.set_shader_parameter(&"fog_color", fog)
	_sky.set_shader_parameter(&"fog_density", haze * smoothstep(20000.0, 9000.0, weather.visibility))


## Umgebung für Nebenansichten wie Spiegel: gleicher Himmel, ohne teure Effekte und ohne
## Tonwertanpassung, denn die übernimmt das Hauptbild.
func create_plain_environment() -> Environment:
	var plain: Environment = _environment.duplicate()
	plain.ssao_enabled = false
	plain.ssil_enabled = false
	plain.ssr_enabled = false
	plain.sdfgi_enabled = false
	plain.glow_enabled = false
	plain.volumetric_fog_enabled = false
	plain.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	plain.tonemap_exposure = 1.0
	_plain.append(plain)
	return plain


func _apply_profile(profile: GraphicsProfile) -> void:
	_environment.ssao_enabled = profile.ssao
	_environment.ssil_enabled = profile.ssil
	_environment.ssr_enabled = profile.ssr
	_environment.ssr_max_steps = profile.ssr_max_steps
	_environment.sdfgi_enabled = profile.sdfgi
	_environment.glow_enabled = profile.glow
	_environment.volumetric_fog_enabled = profile.volumetric_fog
	_sky.set_shader_parameter(&"cloud_steps", profile.cloud_steps)
	_precipitation.configure(profile.precipitation_count)

	# Ohne Überblendung der Schattenkarten: Sie tastet jeden Bildpunkt doppelt ab, und an den Grenzen
	# ist ein Texel der gröberen Karte ohnehin kaum größer als ein Bildpunkt.
	_sun.directional_shadow_max_distance = profile.directional_shadow_distance
	_mirror_sun.directional_shadow_max_distance = _MIRROR_SHADOW_DISTANCE
	for sun: DirectionalLight3D in [_sun, _mirror_sun] as Array[DirectionalLight3D]:
		sun.shadow_normal_bias = profile.shadow_normal_bias
		sun.shadow_contact_shadows_allow = profile.contact_shadows
	_share_mirror_shadows(profile.directional_shadow_size)


## Die Schattenkarte ist für alle Ansichten gleich groß. Mehrere Lichter teilen sie unter sich auf;
## vier lassen der Sonne der Spiegel nur ein Viertel, das schneller gezeichnet und gelesen ist.
func _share_mirror_shadows(size: int) -> void:
	for filler: DirectionalLight3D in _mirror_fillers:
		filler.queue_free()
	_mirror_fillers.clear()
	if size <= _MIRROR_SHADOW_SIZE:
		return
	for number: int in 3:
		var filler: DirectionalLight3D = DirectionalLight3D.new()
		filler.light_energy = 0.0
		filler.light_cull_mask = 0
		filler.layers = RenderLayers.MIRROR
		filler.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		filler.shadow_enabled = true
		filler.shadow_caster_mask = 0
		filler.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		filler.directional_shadow_max_distance = 1.0
		add_child(filler)
		_mirror_fillers.append(filler)
