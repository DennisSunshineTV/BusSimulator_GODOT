class_name Birdsong
extends Node3D
## Singvögel, Krähen, Tauben und Eulen rund um den Zuhörer, je nach Jahreszeit, Tageszeit und Ort.


## Vogel, der von einem Platz aus mehrere Strophen ruft.
class Singer:
	extends RefCounted
	var source: SoundSource
	var songs: Array[StringName]
	var species: Species
	var left: int = 0
	var wait: float = 0.0
	var pitch: float = 1.0


enum Species { BLACKBIRD, GREAT_TIT, CHAFFINCH, SPARROW, CHIFFCHAFF, CROW, WOOD_PIGEON, OWL }

const _SONGS: Dictionary[Species, Array] = {
	Species.BLACKBIRD: SoundLibrary.BLACKBIRDS,
	Species.GREAT_TIT: SoundLibrary.GREAT_TITS,
	Species.CHAFFINCH: SoundLibrary.CHAFFINCHES,
	Species.SPARROW: SoundLibrary.SPARROWS,
	Species.CHIFFCHAFF: SoundLibrary.CHIFFCHAFFS,
	Species.CROW: SoundLibrary.CROWS,
	Species.WOOD_PIGEON: [SoundLibrary.WOOD_PIGEON],
	Species.OWL: [SoundLibrary.OWL],
}
## Pause zwischen zwei Strophen in Sekunden.
const _PAUSES: Dictionary[Species, Vector2] = {
	Species.BLACKBIRD: Vector2(2.0, 5.0),
	Species.GREAT_TIT: Vector2(2.0, 6.0),
	Species.CHAFFINCH: Vector2(5.0, 10.0),
	Species.SPARROW: Vector2(0.8, 3.0),
	Species.CHIFFCHAFF: Vector2(3.0, 8.0),
	Species.CROW: Vector2(2.0, 9.0),
	Species.WOOD_PIGEON: Vector2(6.0, 14.0),
	Species.OWL: Vector2(12.0, 30.0),
}
const _MOST_SINGERS: int = 6
const _DISTANCE: Vector2 = Vector2(14.0, 70.0)
const _GONE_DISTANCE: float = 130.0
const _REACH: float = 9.0

var _singers: Array[Singer] = []
var _wait: float = 1.0


func _ready() -> void:
	name = "Birdsong"
	for _number: int in _MOST_SINGERS:
		var singer: Singer = Singer.new()
		singer.source = SoundSource.create(
			self, Vector3.ZERO, SoundLibrary.SPARROWS[0], SoundMixer.NATURE_OUTSIDE, _REACH
		)
		_singers.append(singer)


## Wie gern eine Art gerade singt, von 0 bis 1. [param woods] und [param houses] beschreiben die
## Umgebung, [param light] das Tageslicht.
static func eagerness(species: Species, day: int, light: float, woods: float, houses: float) -> float:
	# Gesang gehört zur Brutzeit; mitten im Winter rufen nur die Dagebliebenen.
	var breeding: float = smoothstep(50.0, 95.0, day) * (1.0 - smoothstep(175.0, 215.0, day))
	var day_share: float = smoothstep(0.12, 0.4, light)
	var dusk: float = smoothstep(0.01, 0.1, light) * (1.0 - smoothstep(0.35, 0.8, light))
	var trees: float = maxf(woods, houses * 0.6)
	match species:
		Species.BLACKBIRD:
			return breeding * trees * maxf(dusk, day_share * 0.35)
		Species.GREAT_TIT:
			return trees * day_share * maxf(breeding * 0.8, 0.12)
		Species.CHAFFINCH:
			return breeding * trees * day_share * 0.7
		Species.SPARROW:
			return houses * day_share * 0.8
		Species.CHIFFCHAFF:
			return breeding * woods * day_share * 0.6
		Species.CROW:
			return day_share * lerpf(0.3, 0.12, breeding) * (1.0 - 0.5 * houses)
		Species.WOOD_PIGEON:
			return breeding * trees * day_share * 0.4
	return woods * (1.0 - smoothstep(0.0, 0.03, light)) * 0.5


## [param quiet] senkt den Gesang bei Regen und Sturm.
func update(ear: Vector3, woods: float, houses: float, quiet: float, delta: float) -> void:
	for singer: Singer in _singers:
		_sing(singer, ear, delta)
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = randf_range(0.8, 2.6)
	var species: Species = randi() % Species.size() as Species
	var chance: float = eagerness(species, Atmosphere.day, Atmosphere.daylight(), woods, houses) * (1.0 - quiet)
	if randf() > chance * 1.6:
		return
	for singer: Singer in _singers:
		if singer.left == 0 and not singer.source.playing:
			_settle(singer, species, ear)
			return


static func _settle(singer: Singer, species: Species, ear: Vector3) -> void:
	singer.species = species
	singer.songs = []
	singer.songs.assign(_SONGS[species])
	singer.left = randi_range(2, 7)
	singer.wait = 0.0
	singer.pitch = randf_range(0.96, 1.05)
	var is_far: bool = species in [Species.CROW, Species.OWL]
	var distance: float = randf_range(_DISTANCE.x, _DISTANCE.y) * (1.8 if is_far else 1.0)
	var away: Vector2 = Vector2.from_angle(randf() * TAU) * distance
	singer.source.global_position = ear + Vector3(away.x, randf_range(3.0, 9.0), away.y)


static func _sing(singer: Singer, ear: Vector3, delta: float) -> void:
	if singer.left == 0 or singer.source.playing:
		return
	if singer.source.global_position.distance_to(ear) > _GONE_DISTANCE:
		singer.left = 0
		return
	singer.wait -= delta
	if singer.wait > 0.0:
		return
	singer.left -= 1
	var pause: Vector2 = _PAUSES[singer.species]
	singer.wait = randf_range(pause.x, pause.y)
	singer.source.stream = SoundLibrary.stream(singer.songs[randi() % singer.songs.size()])
	singer.source.strike(0.7, singer.pitch)
