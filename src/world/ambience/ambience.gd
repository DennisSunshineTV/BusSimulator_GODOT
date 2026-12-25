class_name Ambience
extends Node3D
## Klang der Landschaft: Wetter, Laub, Tiere, Bäche, ferne Autobahn und Kirchenglocken.

const _LOOK_SECONDS: float = 0.4
const _BLEND_SECONDS: float = 1.6
## Umkreis, in dem Bäume und Häuser gezählt werden.
const _RINGS: PackedFloat32Array = [12.0, 40.0]
const _DIRECTIONS: int = 8
const _HOUSE_REACH: float = 90.0
## Rang der Klänge unter den Aufträgen beim Laden, wie eine Kachel in dieser Entfernung.
const _PRIORITY: float = 300.0
const _CELL: float = 100.0
## Kleinere Kapellen haben kein Uhrwerk.
const _CHURCH_AREA: float = 700.0
const _TOWER_HEIGHT: float = 26.0
const _MOTORWAY_REACH: float = 1800.0
const _BROOK_REACH: float = 60.0

var _world: WorldData
var _areas: Dictionary[StringName, AudioStreamPlayer] = {}
var _birds: Birdsong
var _brook: SoundSource
var _motorway: SoundSource
var _thunder: SoundSource
var _bells: Array[SoundSource] = []
var _ringer: BellRinger = BellRinger.new()
var _churches: PackedVector3Array = []
var _streams: PackedVector3Array = []
var _motorways: PackedVector3Array = []
## Häuser je Rasterquadrat von [constant _CELL] Metern.
var _houses: Dictionary[Vector2i, int] = {}

var _woods: float = 0.4
var _wanted_woods: float = 0.4
var _built: float = 0.3
var _wanted_built: float = 0.3
var _since_look: float = _LOOK_SECONDS
var _until_thunder: float = 12.0


## Ohne [param world] entsteht die ruhige Kulisse des Betriebshofs.
static func create(world: WorldData, outskirts: WorldData) -> Ambience:
	var ambience: Ambience = Ambience.new()
	ambience.name = "Ambience"
	ambience._world = world
	ambience.process_priority = 20
	if world != null:
		ambience._survey(world)
		ambience._find_churches(outskirts)
	return ambience


func _survey(world: WorldData) -> void:
	_find_churches(world)
	for building: BuildingData in world.buildings:
		var center: Vector2 = building.bounds.get_center()
		var cell: Vector2i = Vector2i((center / _CELL).floor())
		_houses[cell] = _houses.get(cell, 0) + 1
	for line: LinearFeature in world.linear_features:
		if line.kind == WorldTypes.LineKind.STREAM:
			_streams.append_array(line.points)
	for road: RoadSegment in world.roads:
		if road.road_class == WorldTypes.RoadClass.MOTORWAY:
			_motorways.append_array(road.points)


func _find_churches(world: WorldData) -> void:
	for building: BuildingData in world.buildings:
		if building.kind != WorldTypes.BuildingKind.CHURCH or Polygons.area(building.footprint) < _CHURCH_AREA:
			continue
		var center: Vector2 = building.bounds.get_center()
		_churches.append(Vector3(center.x, world.height_at(center) + _TOWER_HEIGHT, center.y))


func _ready() -> void:
	SoundLibrary.request(SoundLibrary.for_surroundings(), _PRIORITY)


func _create_sources() -> void:
	for id: StringName in [
		SoundLibrary.RAIN, SoundLibrary.DOWNPOUR, SoundLibrary.WIND, SoundLibrary.LEAVES,
		SoundLibrary.CRICKETS, SoundLibrary.GRASSHOPPERS,
	] as Array[StringName]:
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.stream = SoundLibrary.stream(id)
		player.bus = SoundMixer.NATURE_OUTSIDE
		add_child(player)
		_areas[id] = player
	const CHANNEL: StringName = SoundMixer.NATURE_OUTSIDE
	_brook = SoundSource.create(self, Vector3.ZERO, SoundLibrary.BROOK, CHANNEL, 5.0)
	_motorway = SoundSource.create(self, Vector3.ZERO, SoundLibrary.MOTORWAY, CHANNEL, 70.0)
	_thunder = SoundSource.create(self, Vector3.ZERO, SoundLibrary.THUNDERS[0], CHANNEL, 700.0)
	for id: StringName in SoundLibrary.BELLS:
		var bell: SoundSource = SoundSource.create(self, Vector3.ZERO, id, CHANNEL, 130.0)
		bell.max_polyphony = 8
		_bells.append(bell)
	_birds = Birdsong.new()
	add_child(_birds)


func _process(delta: float) -> void:
	if _birds == null:
		if SoundLibrary.has_all(SoundLibrary.for_surroundings()):
			_create_sources()
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var ear: Vector3 = camera.global_position
	_since_look += delta
	if _since_look > _LOOK_SECONDS:
		_since_look = 0.0
		if _world != null:
			_look_around(ear)
	var blend: float = 1.0 - exp(-delta / _BLEND_SECONDS)
	_woods = lerpf(_woods, _wanted_woods, blend)
	_built = lerpf(_built, _wanted_built, blend)
	_update_weather(delta, ear)
	_update_insects()
	var weather: Weather = Atmosphere.weather
	var quiet: float = clampf(weather.rain * 1.6 + weather.snowfall + (weather.wind - 7.0) * 0.12, 0.0, 1.0)
	_birds.update(ear, _woods, _built, quiet, delta)
	_update_bells(delta, ear)


## Nähert Umgebung und Quellen in der Landschaft; mehrmals je Sekunde genügt.
func _look_around(ear: Vector3) -> void:
	var here: Vector2 = Vector2(ear.x, ear.z)
	var trees: float = 0.0
	for ring: float in _RINGS:
		for step: int in _DIRECTIONS:
			var place: Vector2 = here + Vector2.from_angle(TAU * step / _DIRECTIONS) * ring
			match _world.ground_at(place):
				WorldTypes.Ground.FOREST:
					trees += 1.0
				WorldTypes.Ground.SCRUB:
					trees += 0.5
				WorldTypes.Ground.LAWN:
					trees += 0.3
	_wanted_woods = clampf(trees / (_RINGS.size() * _DIRECTIONS), 0.06, 1.0)
	_wanted_built = clampf(_count_houses(here) / 14.0, 0.0, 1.0)
	_follow(_brook, _streams, ear, _BROOK_REACH, 0.55)
	_follow(_motorway, _motorways, ear, _MOTORWAY_REACH, 0.8)


func _count_houses(here: Vector2) -> float:
	var result: int = 0
	var from: Vector2i = Vector2i(((here - Vector2.ONE * _HOUSE_REACH) / _CELL).floor())
	var to: Vector2i = Vector2i(((here + Vector2.ONE * _HOUSE_REACH) / _CELL).floor())
	for y: int in range(from.y, to.y + 1):
		for x: int in range(from.x, to.x + 1):
			result += _houses.get(Vector2i(x, y), 0)
	return float(result)


## Setzt eine Quelle an die nächste Stelle eines Bachs oder einer Autobahn.
static func _follow(
	source: SoundSource, places: PackedVector3Array, ear: Vector3, reach: float, level: float
) -> void:
	var nearest: Vector3 = Vector3.INF
	var least: float = reach * reach
	for place: Vector3 in places:
		var distance: float = ear.distance_squared_to(place)
		if distance < least:
			least = distance
			nearest = place
	if nearest == Vector3.INF:
		source.stop()
		return
	source.position = nearest
	# Zum Rand hin verklingt die Quelle, statt abzureißen.
	source.hold(level * (1.0 - smoothstep(0.6, 1.0, sqrt(least) / reach)))


func _update_weather(delta: float, ear: Vector3) -> void:
	var weather: Weather = Atmosphere.weather
	var heavy: float = smoothstep(0.45, 1.0, weather.rain)
	_hold(SoundLibrary.RAIN, sqrt(minf(weather.rain * 2.0, 1.0)) * (1.0 - heavy) * 0.45)
	_hold(SoundLibrary.DOWNPOUR, heavy * 0.65)
	var gale: float = clampf(weather.wind / 14.0, 0.0, 1.2)
	# Schnee schluckt den Schall.
	var hush: float = 1.0 - 0.5 * Atmosphere.ground.snow
	_hold(SoundLibrary.WIND, (0.06 + 0.7 * gale ** 1.5) * hush)
	_hold(SoundLibrary.LEAVES, gale * _woods * Season.leaf_share(Atmosphere.day) * 0.9)
	_until_thunder -= delta * (1.0 if weather.rain > 0.8 and Atmosphere.temperature() > 10.0 else 0.0)
	if _until_thunder <= 0.0:
		_until_thunder = randf_range(18.0, 60.0)
		var away: Vector2 = Vector2.from_angle(randf() * TAU) * randf_range(700.0, 2400.0)
		_thunder.position = ear + Vector3(away.x, 400.0, away.y)
		_thunder.stream = SoundLibrary.stream(SoundLibrary.THUNDERS[randi() % SoundLibrary.THUNDERS.size()])
		_thunder.strike(1.0, randf_range(0.85, 1.1))


## Grillen zirpen an warmen Abenden, Heuschrecken in der Sonne auf trockenen Wiesen.
func _update_insects() -> void:
	var day: int = Atmosphere.day
	var summer: float = smoothstep(135.0, 170.0, day) * (1.0 - smoothstep(255.0, 285.0, day))
	var warmth: float = smoothstep(11.0, 19.0, Atmosphere.temperature())
	var dry: float = 1.0 - smoothstep(0.02, 0.2, Atmosphere.weather.rain)
	var light: float = Atmosphere.daylight()
	var open: float = (1.0 - _built * 0.7) * summer * warmth * dry
	_hold(SoundLibrary.CRICKETS, open * (1.0 - smoothstep(0.05, 0.35, light)) * 0.4)
	_hold(SoundLibrary.GRASSHOPPERS, open * smoothstep(0.5, 0.9, light) * (1.0 - _woods) * 0.22)


func _hold(id: StringName, level: float) -> void:
	var player: AudioStreamPlayer = _areas[id]
	player.volume_db = linear_to_db(maxf(level, 0.0001))
	if level > 0.002 and not player.playing:
		player.play(randf() * player.stream.get_length())
	elif level <= 0.002 and player.playing:
		player.stop()


func _update_bells(delta: float, ear: Vector3) -> void:
	var bell: int = _ringer.update(Atmosphere.hours, delta)
	if bell < 0 or _churches.is_empty():
		return
	var nearest: Vector3 = _churches[0]
	for church: Vector3 in _churches:
		if ear.distance_squared_to(church) < ear.distance_squared_to(nearest):
			nearest = church
	_bells[bell].position = nearest
	_bells[bell].strike(0.8)
