class_name SoundLibrary
extends RefCounted
## Vorrat aller Klänge. Jeder entsteht beim ersten Bedarf aus einem Rezept in [code]synth[/code];
## [method build] rechnet mehrere vorab auf Arbeitsthreads.

const MOTOR: StringName = &"motor"
const INVERTER: StringName = &"inverter"
const AUXILIARIES: StringName = &"auxiliaries"
const RETARDER: StringName = &"retarder"
const ROAD_DRY: StringName = &"road_dry"
const ROAD_WET: StringName = &"road_wet"
const ROAD_GRAVEL: StringName = &"road_gravel"
const ROAD_SNOW: StringName = &"road_snow"
const AIRSTREAM: StringName = &"airstream"
const RATTLE: StringName = &"rattle"
const BUMP: StringName = &"bump"
const CRASH: StringName = &"crash"
const BRAKE_RELEASE: StringName = &"brake_release"
const BRAKE_SQUEAL: StringName = &"brake_squeal"
const PARKING_SET: StringName = &"parking_set"
const PARKING_RELEASED: StringName = &"parking_released"
const PURGE: StringName = &"purge"
const AIR_FLOW: StringName = &"air_flow"
const SWING_OPEN: StringName = &"swing_open"
const SWING_CLOSE: StringName = &"swing_close"
const PLUG_OPEN: StringName = &"plug_open"
const PLUG_CLOSE: StringName = &"plug_close"
const DOOR_WARNING: StringName = &"door_warning"
const REVERSE_WARNING: StringName = &"reverse_warning"
const GONG: StringName = &"gong"
const STOP_REQUEST: StringName = &"stop_request"
const TICKET: StringName = &"ticket"
const HORN: StringName = &"horn"
const RELAY_ON: StringName = &"relay_on"
const RELAY_OFF: StringName = &"relay_off"
const SWITCH: StringName = &"switch"
const WIPER_WET: StringName = &"wiper_wet"
const WIPER_DRY: StringName = &"wiper_dry"
const MURMUR: StringName = &"murmur"
const STEP_INSIDE: StringName = &"step_inside"
const STEP_OUTSIDE: StringName = &"step_outside"
const RAIN: StringName = &"rain"
const DOWNPOUR: StringName = &"downpour"
const RAIN_ROOF: StringName = &"rain_roof"
const DOWNPOUR_ROOF: StringName = &"downpour_roof"
const WIND: StringName = &"wind"
const LEAVES: StringName = &"leaves"
const BROOK: StringName = &"brook"
const MOTORWAY: StringName = &"motorway"
const CRICKETS: StringName = &"crickets"
const GRASSHOPPERS: StringName = &"grasshoppers"
const WOOD_PIGEON: StringName = &"wood_pigeon"
const OWL: StringName = &"owl"
const SLIDING_OPEN: StringName = &"sliding_open"
const SLIDING_CLOSE: StringName = &"sliding_close"
const HINGED_OPEN: StringName = &"hinged_open"
const HINGED_CLOSE: StringName = &"hinged_close"
const SHOP_BELL: StringName = &"shop_bell"
const FRIDGES: StringName = &"fridges"
const VENTILATION: StringName = &"ventilation"
const SCANNER: StringName = &"scanner"
const PRESS: StringName = &"press"
const HOVER: StringName = &"hover"

const THUNDERS: Array[StringName] = [&"thunder_0", &"thunder_1", &"thunder_2"]
const BLACKBIRDS: Array[StringName] = [&"blackbird_0", &"blackbird_1", &"blackbird_2", &"blackbird_3"]
const GREAT_TITS: Array[StringName] = [&"great_tit_0", &"great_tit_1", &"great_tit_2"]
const CHAFFINCHES: Array[StringName] = [&"chaffinch_0", &"chaffinch_1"]
const SPARROWS: Array[StringName] = [&"sparrow_0", &"sparrow_1", &"sparrow_2"]
const CHIFFCHAFFS: Array[StringName] = [&"chiffchaff_0", &"chiffchaff_1"]
const CROWS: Array[StringName] = [&"crow_0", &"crow_1", &"crow_2"]
## Von der größten zur kleinsten Glocke, mit ihren Schlagtönen es', ges' und as'.
const BELLS: Array[StringName] = [&"bell_0", &"bell_1", &"bell_2"]
const _BELL_PITCHES: PackedFloat32Array = [311.1, 370.0, 415.3]

const BIRDSONG: Array[Array] = [BLACKBIRDS, GREAT_TITS, CHAFFINCHES, SPARROWS, CHIFFCHAFFS, CROWS]
const INTERFACE: Array[StringName] = [PRESS, HOVER]

static var _recipes: Dictionary[StringName, Callable] = _create_recipes()
static var _streams: Dictionary[StringName, AudioStreamWAV] = {}
## Klänge, die gerade auf einem Arbeitsthread entstehen.
static var _pending: Dictionary[StringName, bool] = {}


## Klang nach Kennung. Fehlt er noch, wird er sofort berechnet.
static func stream(id: StringName) -> AudioStreamWAV:
	if id not in _streams:
		_streams[id] = forge(id)
	return _streams[id]


## Berechnet einen Klang neu; läuft auch auf Arbeitsthreads.
static func forge(id: StringName) -> AudioStreamWAV:
	return _recipes[id].call()


static func all() -> Array[StringName]:
	return _recipes.keys()


## Berechnet alle fehlenden Klänge im Hintergrund und wartet auf sie.
static func build(wanted: Array[StringName], tree: SceneTree) -> void:
	request(wanted)
	while not has_all(wanted):
		await tree.process_frame


static func has_all(wanted: Array[StringName]) -> bool:
	return wanted.all(func(id: StringName) -> bool: return id in _streams)


## Lässt fehlende Klänge nebenher entstehen. Kleinere [param priority] kommt zuerst an die Reihe.
static func request(wanted: Array[StringName], priority: float = 0.0) -> void:
	for id: StringName in wanted:
		if id not in _streams and id not in _pending:
			_pending[id] = true
			Jobs.submit(forge.bind(id), _keep.bind(id), priority)


static func _keep(result: AudioStreamWAV, id: StringName) -> void:
	_streams[id] = result
	_pending.erase(id)


## Kennung einer Motorschleife: Größe, Drehzahlstufe aus [constant EngineSynth.RPMS], Last oder Schub.
static func diesel(size: EngineSynth.Size, step: int, is_loaded: bool) -> StringName:
	return StringName("diesel_%d_%d_%s" % [size, step, "load" if is_loaded else "coast"])


static func for_surroundings() -> Array[StringName]:
	var result: Array[StringName] = [
		RAIN, DOWNPOUR, WIND, LEAVES, BROOK, MOTORWAY, CRICKETS, GRASSHOPPERS, WOOD_PIGEON, OWL,
	]
	for group: Array in BIRDSONG + [THUNDERS, BELLS]:
		result.append_array(group)
	return result


static func _create_recipes() -> Dictionary[StringName, Callable]:
	var result: Dictionary[StringName, Callable] = {
		MOTOR: EngineSynth.motor, INVERTER: EngineSynth.inverter, AUXILIARIES: EngineSynth.auxiliaries,
		RETARDER: EngineSynth.retarder,
		ROAD_DRY: RoadSynth.dry, ROAD_WET: RoadSynth.wet, ROAD_GRAVEL: RoadSynth.gravel, ROAD_SNOW: RoadSynth.snow,
		AIRSTREAM: RoadSynth.wind, RATTLE: RoadSynth.rattle, BUMP: RoadSynth.bump, CRASH: RoadSynth.crash,
		BRAKE_RELEASE: AirSynth.brake_release, BRAKE_SQUEAL: SignalSynth.brake_squeal,
		PARKING_SET: AirSynth.parking_set, PARKING_RELEASED: AirSynth.parking_released,
		PURGE: AirSynth.purge, AIR_FLOW: AirSynth.flow,
		SWING_OPEN: AirSynth.swing_door.bind(true), SWING_CLOSE: AirSynth.swing_door.bind(false),
		PLUG_OPEN: AirSynth.plug_door.bind(true), PLUG_CLOSE: AirSynth.plug_door.bind(false),
		DOOR_WARNING: SignalSynth.door_warning, REVERSE_WARNING: SignalSynth.reverse_warning,
		GONG: SignalSynth.gong, STOP_REQUEST: SignalSynth.stop_request, TICKET: SignalSynth.ticket,
		HORN: SignalSynth.horn, RELAY_ON: SignalSynth.relay.bind(true), RELAY_OFF: SignalSynth.relay.bind(false),
		SWITCH: SignalSynth.switch_click,
		WIPER_WET: SignalSynth.wiper.bind(false), WIPER_DRY: SignalSynth.wiper.bind(true),
		PRESS: SignalSynth.press, HOVER: SignalSynth.hover,
		MURMUR: PeopleSynth.murmur, STEP_INSIDE: PeopleSynth.step.bind(true), STEP_OUTSIDE: PeopleSynth.step.bind(false),
		SLIDING_OPEN: ShopSynth.sliding_door.bind(true), SLIDING_CLOSE: ShopSynth.sliding_door.bind(false),
		HINGED_OPEN: ShopSynth.hinged_door.bind(true), HINGED_CLOSE: ShopSynth.hinged_door.bind(false),
		SHOP_BELL: ShopSynth.bell, FRIDGES: ShopSynth.fridges, VENTILATION: ShopSynth.ventilation,
		SCANNER: ShopSynth.scanner,
		RAIN: WeatherSynth.rain.bind(false), DOWNPOUR: WeatherSynth.rain.bind(true),
		RAIN_ROOF: WeatherSynth.roof.bind(false), DOWNPOUR_ROOF: WeatherSynth.roof.bind(true),
		WIND: WeatherSynth.wind, LEAVES: WeatherSynth.leaves, BROOK: WeatherSynth.brook, MOTORWAY: WeatherSynth.motorway,
		CRICKETS: NatureSynth.crickets, GRASSHOPPERS: NatureSynth.grasshoppers,
		WOOD_PIGEON: NatureSynth.wood_pigeon, OWL: NatureSynth.owl,
	}
	_add_variants(result, THUNDERS, WeatherSynth.thunder)
	_add_variants(result, BLACKBIRDS, NatureSynth.blackbird)
	_add_variants(result, GREAT_TITS, NatureSynth.great_tit)
	_add_variants(result, CHAFFINCHES, NatureSynth.chaffinch)
	_add_variants(result, SPARROWS, NatureSynth.sparrow)
	_add_variants(result, CHIFFCHAFFS, NatureSynth.chiffchaff)
	_add_variants(result, CROWS, NatureSynth.crow)
	for index: int in BELLS.size():
		result[BELLS[index]] = NatureSynth.bell.bind(_BELL_PITCHES[index])
	for size: EngineSynth.Size in EngineSynth.Size.values() as Array[EngineSynth.Size]:
		for step: int in EngineSynth.RPMS.size():
			result[diesel(size, step, true)] = EngineSynth.diesel.bind(EngineSynth.RPMS[step], 1.0, size)
			result[diesel(size, step, false)] = EngineSynth.diesel.bind(EngineSynth.RPMS[step], 0.0, size)
	return result


static func _add_variants(
	result: Dictionary[StringName, Callable], ids: Array[StringName], recipe: Callable
) -> void:
	for number: int in ids.size():
		result[ids[number]] = recipe.bind(number)
