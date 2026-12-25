extends Node
## Autoload [code]Atmosphere[/code]: Uhrzeit, Datum, Wetter und Bodenzustand der Spielwelt.
##
## Himmel, Licht, Fahrphysik und Anzeigen lesen von hier. Oberflächen bekommen Nässe,
## Schnee und Jahreszeit über globale Shaderwerte. Im Pausenmenü steht die Zeit still.

signal weather_changed(kind: Weather.Kind)

## Spielzeit je Echtzeit, passend zur Einstellung [constant SettingKeys.TIME_SPEED].
const TIME_SPEEDS: PackedFloat32Array = [0.0, 1.0, 5.0, 15.0, 60.0]
## Schlüssel für die Kommandozeile, Reihenfolge wie [enum Weather.Kind] und [enum Season.Id].
const _WEATHER_KEYS: PackedStringArray = [
	"sonnig", "heiter", "bedeckt", "regen", "starkregen", "nebel", "schnee",
]
const _SEASON_KEYS: PackedStringArray = ["fruehling", "sommer", "herbst", "winter"]
const _WIND_DIRECTION: Vector3 = Vector3(0.921, 0.0, 0.39)
## Danach wiederholen sich die Bewegungen in wind.gdshaderinc.
const _WIND_CYCLE: float = TAU * 100.0
## Dauer eines Wetterwechsels in Echtzeit.
const _CHOSEN_CHANGE_SECONDS: float = 18.0
const _NATURAL_CHANGE_SECONDS: float = 80.0
## Der Boden reagiert mindestens so schnell, damit man Wetterwechsel auch bei
## langsamer Uhr erlebt.
const _GROUND_SPEED: float = 20.0
const _SPELL_HOURS: Vector2 = Vector2(1.0, 3.5)
## Auch in Echtzeit wechselt das Wetter während einer Schicht.
const _LEAST_SPELL_SPEED: float = 6.0
## Folgewetter mit Gewicht für das wechselhafte Wetter.
const _FOLLOWERS: Dictionary[Weather.Kind, Array] = {
	Weather.Kind.CLEAR: [Weather.Kind.FAIR, Weather.Kind.FAIR, Weather.Kind.OVERCAST],
	Weather.Kind.FAIR: [Weather.Kind.CLEAR, Weather.Kind.OVERCAST, Weather.Kind.RAIN],
	Weather.Kind.OVERCAST: [Weather.Kind.FAIR, Weather.Kind.RAIN, Weather.Kind.RAIN, Weather.Kind.FOG],
	Weather.Kind.RAIN: [Weather.Kind.OVERCAST, Weather.Kind.FAIR, Weather.Kind.DOWNPOUR],
	Weather.Kind.DOWNPOUR: [Weather.Kind.RAIN, Weather.Kind.FAIR],
	Weather.Kind.FOG: [Weather.Kind.OVERCAST, Weather.Kind.CLEAR],
	Weather.Kind.SNOW: [Weather.Kind.OVERCAST, Weather.Kind.FAIR],
}

## Tag im Jahr und Uhrzeit in Stunden.
var day: int = Season.DAYS[Season.Id.SUMMER]
var hours: float = 15.0
var time_speed: float = 0.0
## Im Liniendienst läuft die Uhr in Echtzeit, damit der Fahrplan stimmt.
var is_real_time: bool = false
## Ob die Uhr läuft. Das Hauptmenü zeigt eine stehende Tageszeit.
var is_running: bool = false
var weather: Weather = Weather.create(Weather.Kind.FAIR)
var ground: GroundCondition = GroundCondition.new()
## Wetter, das herrscht oder gerade aufzieht.
var kind: Weather.Kind = Weather.Kind.FAIR
## Ob das Wetter von selbst wechselt.
var is_changeable: bool = false
## Uhrzeit durch einen Startparameter festgelegt; Prüfansichten ändern sie dann nicht.
var is_time_fixed: bool = false
## Verwehung der Wolken in Metern.
var cloud_drift: Vector2 = Vector2.ZERO

var _from: Weather = weather
var _to: Weather = weather
var _change: float = 1.0
var _change_seconds: float = 1.0
var _spell_hours: float = 2.0
var _wind_clock: float = 0.0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _published: Dictionary[StringName, Variant] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_random.seed = 350
	Settings.changed.connect(_on_setting_changed)
	apply_settings()
	_apply_options(LaunchOptions.current())


func _apply_options(options: LaunchOptions) -> void:
	if options.season in _SEASON_KEYS:
		day = Season.DAYS[_SEASON_KEYS.find(options.season)]
	if options.weather in _WEATHER_KEYS:
		is_changeable = false
		if options.weather == "schnee" and options.season.is_empty():
			day = Season.DAYS[Season.Id.WINTER]
		set_weather(_WEATHER_KEYS.find(options.weather) as Weather.Kind, 0.0)
	var parts: PackedStringArray = options.time.split(":")
	if parts[0].is_valid_float():
		hours = fposmod(parts[0].to_float() + (parts[1].to_float() / 60.0 if parts.size() > 1 else 0.0), 24.0)
		is_time_fixed = true


## Stellt die Uhr so, dass die Sonne im angegebenen Azimut steht.
func place_sun(azimuth: float) -> void:
	if not is_time_fixed:
		hours = SolarPosition.hours_at_azimuth(day, azimuth)


## Stellt Uhrzeit, Jahreszeit und Wetter ohne Übergang so ein, wie der Spieler gewählt hat.
func apply_settings() -> void:
	hours = Settings.get_float(SettingKeys.START_HOUR)
	day = Season.DAYS[Settings.get_int(SettingKeys.SEASON)]
	time_speed = TIME_SPEEDS[Settings.get_int(SettingKeys.TIME_SPEED)]
	_choose_weather(true)


func _on_setting_changed(key: StringName, _value: Variant) -> void:
	match key:
		SettingKeys.START_HOUR:
			hours = Settings.get_float(key)
		SettingKeys.SEASON:
			day = Season.DAYS[Settings.get_int(key)]
			if season() != Season.Id.WINTER and kind == Weather.Kind.SNOW:
				Settings.change(SettingKeys.WEATHER, 0)
			ground.settle(weather, temperature())
		SettingKeys.TIME_SPEED:
			time_speed = TIME_SPEEDS[Settings.get_int(key)]
		SettingKeys.WEATHER:
			_choose_weather(not is_running)
			if kind == Weather.Kind.SNOW and season() != Season.Id.WINTER:
				Settings.change(SettingKeys.SEASON, Season.Id.WINTER)


func _choose_weather(instantly: bool) -> void:
	var choice: int = Settings.get_int(SettingKeys.WEATHER)
	is_changeable = choice == 0
	var wanted: Weather.Kind = Weather.Kind.FAIR if is_changeable else (choice - 1) as Weather.Kind
	set_weather(wanted, 0.0 if instantly else _CHOSEN_CHANGE_SECONDS)


## Lässt das Wetter in [param seconds] umschlagen; 0 wechselt sofort samt Bodenzustand.
func set_weather(wanted: Weather.Kind, seconds: float) -> void:
	kind = wanted
	_from = weather.copy()
	_to = Weather.create(wanted)
	_change_seconds = seconds
	_change = 0.0
	_spell_hours = _random.randf_range(_SPELL_HOURS.x, _SPELL_HOURS.y)
	if seconds <= 0.0:
		_change = 1.0
		weather = _to.copy()
		ground.settle(weather, temperature())
	weather_changed.emit(kind)


func season() -> Season.Id:
	return Season.of(day)


## Lufttemperatur in Grad Celsius; am wärmsten ist es gegen 15 Uhr.
func temperature() -> float:
	var value: float = (
		Season.mean_temperature(day) + weather.temperature_shift
		+ 4.0 * cos(TAU * (hours - 15.0) / 24.0) * (1.0 - 0.6 * weather.cloud_cover)
	)
	return minf(value, 0.0) if weather.snowfall > 0.05 else value


## Uhrzeit als „hh:mm“.
func clock_text() -> String:
	var minutes: int = floori(hours * 60.0)
	return "%02d:%02d" % [floori(minutes / 60.0) % 24, minutes % 60]


## Tageslicht von 0 (Nacht) bis 1, gedämpft durch Wolken.
func daylight() -> float:
	var sun: float = smoothstep(-7.0, 9.0, SolarPosition.sun(day, hours).x)
	return sun * (1.0 - 0.45 * weather.cloud_cover * weather.cloud_depth)


## Helligkeit der Straßenlaternen von 0 bis 1. Dämmerungsschalter lösen erst aus, wenn die Sonne
## einige Grad unter dem Horizont steht.
func lamp_level() -> float:
	return 1.0 - smoothstep(0.14, 0.2, daylight())


## Ob man bei diesem Licht und dieser Sicht mit Abblendlicht fährt.
func needs_headlights() -> bool:
	return daylight() < 0.5 or weather.rain > 0.1 or weather.snowfall > 0.1 or weather.visibility < 1000.0


func is_dark() -> bool:
	return daylight() < 0.34


## Niederschlag, der als Wasser auf Scheiben ankommt, 0 bis 1.
func glass_rate() -> float:
	return maxf(weather.rain, weather.snowfall * 0.4)


## Helligkeit von Anzeigen und Bildschirmen.
func screen_level() -> float:
	return lerpf(0.24, 1.0, smoothstep(0.1, 0.6, daylight()))


## Anteil der Räume, in denen Licht brennt.
func lit_share() -> float:
	const SHARES: PackedFloat32Array = [
		0.1, 0.05, 0.03, 0.03, 0.04, 0.12, 0.3, 0.36, 0.26, 0.2, 0.18, 0.18,
		0.18, 0.18, 0.18, 0.2, 0.28, 0.4, 0.48, 0.52, 0.52, 0.46, 0.34, 0.2,
	]
	var hour: int = floori(hours) % 24
	var share: float = lerpf(SHARES[hour], SHARES[(hour + 1) % 24], hours - floorf(hours))
	return share * (1.0 - smoothstep(0.35, 0.6, daylight()))


func _process(delta: float) -> void:
	if is_running and not get_tree().paused:
		advance(delta)
	elif _change < 1.0:
		# Im Pausenmenü sieht man das neu gewählte Wetter schon aufziehen.
		_blend_weather(delta)
	_wind_clock = fmod(_wind_clock + delta, _WIND_CYCLE)
	publish()


func _blend_weather(delta: float) -> void:
	_change = minf(1.0, _change + delta / _change_seconds)
	weather = Weather.mix(_from, _to, _change)


## Schreibt Uhr und Wetter um [param delta] Sekunden Echtzeit fort.
func advance(delta: float) -> void:
	var pace: float = 1.0 if is_real_time else time_speed
	hours += delta * pace / 3600.0
	if hours >= 24.0:
		hours -= 24.0
		day = day % Season.DAYS_PER_YEAR + 1
	if _change < 1.0:
		_blend_weather(delta)
	elif is_changeable:
		_spell_hours -= delta * maxf(pace, _LEAST_SPELL_SPEED if is_real_time else 0.0) / 3600.0
		if _spell_hours <= 0.0:
			set_weather(_next_kind(), _NATURAL_CHANGE_SECONDS)
	cloud_drift += Vector2(_WIND_DIRECTION.x, _WIND_DIRECTION.z) * weather.wind * 2.2 * delta * (
		clampf(pace, 1.0, 12.0)
	)
	ground.advance(
		delta * maxf(pace, _GROUND_SPEED), weather, temperature(),
		daylight() * (1.0 - weather.cloud_cover)
	)


func _next_kind() -> Weather.Kind:
	var options: Array = _FOLLOWERS[kind]
	var next: Weather.Kind = options[_random.randi() % options.size()]
	var is_cold: bool = Season.mean_temperature(day) < 4.0
	if is_cold and next in [Weather.Kind.RAIN, Weather.Kind.DOWNPOUR]:
		return Weather.Kind.SNOW
	return next


## Gibt den Zustand an die Shader weiter; unveränderte Werte werden übersprungen.
func publish() -> void:
	_set_global(
		&"ground_weather",
		Vector4(ground.wetness, ground.puddles, ground.snow, ground.road_snow)
	)
	_set_global(&"falling_weather", Vector4(weather.rain, weather.snowfall, 0.0, 0.0))
	_set_global(&"season_state", Vector4(
		Season.leaf_share(day), Season.autumn_color(day), Season.dormancy(day), Season.freshness(day)
	))
	_set_global(&"town_lights", Vector4(lamp_level(), lit_share(), hours, 0.0))
	_set_global(&"wind", _WIND_DIRECTION * weather.wind + Vector3.UP * _wind_clock)


func _set_global(parameter: StringName, value: Variant) -> void:
	if _published.get(parameter) == value:
		return
	_published[parameter] = value
	RenderingServer.global_shader_parameter_set(parameter, value)
