class_name SoundMixer
extends RefCounted
## Mischpult: legt die Tonkanäle an, folgt den Einstellungen und dämpft, was die Buswand trennt.

## Außen am Bus und in der Landschaft; im Bus klingt beides dumpfer.
const VEHICLE_OUTSIDE: StringName = &"VehicleOutside"
const NATURE_OUTSIDE: StringName = &"NatureOutside"
## Im Innenraum; von draußen klingt es dumpfer.
const VEHICLE_INSIDE: StringName = &"VehicleInside"
const NATURE_INSIDE: StringName = &"NatureInside"
## In einem Geschäft; von draußen klingt es dumpfer.
const ROOMS: StringName = &"Rooms"
## An einer Tür zwischen drinnen und draußen, von beiden Seiten gleich laut.
const DOORWAYS: StringName = &"Doorways"
## In der Buswand selbst, von beiden Seiten gleich laut.
const VEHICLE_DOORS: StringName = &"VehicleDoors"
const VOICES: StringName = &"Voices"
const INTERFACE: StringName = &"Interface"

const _VEHICLE: StringName = &"Vehicle"
const _NATURE: StringName = &"Nature"
const _OPEN_CUTOFF: float = 20000.0
## Grenzfrequenz und Pegel hinter geschlossenen Türen; Körperschall des eigenen Busses kommt
## stärker durch als Geräusche der Landschaft.
const _WALL_CUTOFF: float = 1000.0
const _VEHICLE_WALL_DB: float = -5.0
const _NATURE_WALL_DB: float = -11.0
const _CABIN_WALL_DB: float = -17.0
## Dauergeräusche des Busses gegenüber einzelnen Klängen.
const _VEHICLE_GAIN_DB: float = 7.0
const _SILENT_DB: float = -80.0

## Ohne Mischpult, etwa in Fahrtests, bleibt jede Einstellung folgenlos.
static var _is_set_up: bool = false
## Ausblendung der Spielwelt hinter dem Ladebildschirm.
static var _world_level: float = 0.0
static var _inside: float = 0.0
static var _openness: float = 0.0
## Dasselbe für ein Geschäft, in dem der Fahrer zu Fuß ist.
static var _in_room: float = 0.0
static var _room_openness: float = 0.0
## Wie viel von den Durchsagen beim Zuhörer ankommt.
static var _speech_share: float = 0.0


static func setup() -> void:
	if _is_set_up:
		return
	_is_set_up = true
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	_add(_VEHICLE, &"Master", false)
	_add(VEHICLE_OUTSIDE, _VEHICLE, true)
	_add(VEHICLE_INSIDE, _VEHICLE, true)
	_add(VEHICLE_DOORS, _VEHICLE, false)
	_add(_NATURE, &"Master", false)
	_add(NATURE_OUTSIDE, _NATURE, true)
	_add(NATURE_INSIDE, _NATURE, true)
	_add(ROOMS, _NATURE, true)
	_add(DOORWAYS, _NATURE, false)
	_add(VOICES, &"Master", true)
	_add(INTERFACE, &"Master", false)
	Settings.changed.connect(_on_setting_changed)
	_apply_volumes()
	# Tests, Messungen und Aufnahmen sollen niemanden stören.
	if LaunchOptions.current().is_automated():
		AudioServer.set_bus_mute(0, true)


static func _add(name: StringName, target: StringName, is_muffled: bool) -> void:
	var index: int = AudioServer.bus_count
	AudioServer.add_bus(index)
	AudioServer.set_bus_name(index, name)
	AudioServer.set_bus_send(index, target)
	if is_muffled:
		AudioServer.add_bus_effect(index, AudioEffectLowPassFilter.new())


static func _on_setting_changed(_key: StringName, _value: Variant) -> void:
	_apply_volumes()


static func _apply_volumes() -> void:
	_set_level(&"Master", _loudness(SettingKeys.VOLUME))
	_set_level(_VEHICLE, _loudness(SettingKeys.VEHICLE_VOLUME) * _world_level)
	_set_level(_NATURE, _loudness(SettingKeys.SURROUNDINGS_VOLUME) * _world_level)
	_set_level(INTERFACE, _loudness(SettingKeys.INTERFACE_VOLUME))
	_apply_listener()


## Reglerstellung als Verstärkung; quadratisch empfindet das Ohr sie als gleichmäßig.
static func _loudness(key: StringName) -> float:
	return Settings.get_float(key) ** 2.0


static func _set_level(name: StringName, level: float, offset_db: float = 0.0) -> void:
	AudioServer.set_bus_volume_db(
		AudioServer.get_bus_index(name), maxf(linear_to_db(maxf(level, 0.00001)) + offset_db, _SILENT_DB)
	)


## Blendet Bus und Landschaft ein oder aus; 0 ist stumm.
static func set_world_level(level: float) -> void:
	_world_level = level
	if _is_set_up:
		_apply_volumes()


## Wo zugehört wird: [param inside] ist 1 im Bus und 0 draußen, [param openness] der Anteil
## offener Türen.
static func set_listener(inside: float, openness: float) -> void:
	if inside == _inside and openness == _openness:
		return
	_inside = inside
	_openness = openness
	if _is_set_up:
		_apply_listener()


## Ob in einem Geschäft zugehört wird und wie weit dessen Tür offen steht.
static func set_room(inside: float, openness: float) -> void:
	if inside == _in_room and openness == _room_openness:
		return
	_in_room = inside
	_room_openness = openness
	if _is_set_up:
		_apply_listener()


static func _apply_listener() -> void:
	var inside: float = _inside
	var wall: float = 1.0 - 0.72 * _openness
	var room_wall: float = 1.0 - 0.6 * _room_openness
	var outside: float = maxf(inside * wall, _in_room * room_wall)
	_muffle(ROOMS, (1.0 - _in_room) * room_wall, _CABIN_WALL_DB)
	_muffle(VEHICLE_OUTSIDE, outside, _VEHICLE_WALL_DB, db_to_linear(_VEHICLE_GAIN_DB))
	_muffle(NATURE_OUTSIDE, outside, _NATURE_WALL_DB)
	_muffle(VEHICLE_INSIDE, (1.0 - inside) * wall, _CABIN_WALL_DB)
	_muffle(NATURE_INSIDE, 1.0 - inside, _SILENT_DB)
	_speech_share = db_to_linear(_CABIN_WALL_DB * (1.0 - inside) * wall)
	_muffle(VOICES, (1.0 - inside) * wall, _CABIN_WALL_DB, _loudness(SettingKeys.VOICES_VOLUME) * _world_level)


## Lautstärke für die Sprachausgabe, die nicht durch die Tonkanäle läuft.
static func speech_level() -> float:
	if AudioServer.is_bus_mute(0):
		return 0.0
	return _loudness(SettingKeys.VOLUME) * _loudness(SettingKeys.VOICES_VOLUME) * _world_level * _speech_share


static func _muffle(name: StringName, share: float, wall_db: float, level: float = 1.0) -> void:
	_set_level(name, level, wall_db * share)
	var index: int = AudioServer.get_bus_index(name)
	var effect: AudioEffectLowPassFilter = AudioServer.get_bus_effect(index, 0)
	# Tonhöhen empfindet das Ohr im Verhältnis, deshalb wandert die Grenze logarithmisch.
	effect.cutoff_hz = _OPEN_CUTOFF * pow(_WALL_CUTOFF / _OPEN_CUTOFF, share)
	AudioServer.set_bus_effect_enabled(index, 0, share > 0.01)


## Verstummt, solange das Fenster im Hintergrund liegt.
static func set_focused(is_focused: bool) -> void:
	if not LaunchOptions.current().is_automated():
		AudioServer.set_bus_mute(0, not is_focused and Settings.get_bool(SettingKeys.MUTE_IN_BACKGROUND))
