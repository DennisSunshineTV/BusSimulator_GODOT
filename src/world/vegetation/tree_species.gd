class_name TreeSpecies
extends RefCounted
## Wuchsform, Laub und Rinde einer Pflanzenart.

enum Id { OAK, BEECH, BIRCH, SPRUCE, FRUIT, BUSH, LINDEN, FLOWERING, THUJA }
enum Habit { BROADLEAF, CONIFER, SHRUB, COLUMN }

## Verschieden gewachsene Exemplare je Art.
const VARIANTS: int = 2

## Entsteht schon beim Laden der Klasse: Kachelaufträge fragen aus mehreren Threads zugleich danach.
static var _all: Array[TreeSpecies] = _create_all()

var id: Id
var habit: Habit = Habit.BROADLEAF
var height: float = 14.0
## Kronenansatz als Anteil der Höhe.
var crown_start: float = 0.25
var crown_radius: float = 4.5
var trunk_radius: float = 0.28
## Wie weit der Stamm durch die Krone läuft: 0 löst sich am Ansatz auf, 1 reicht zur Spitze.
var leader: float = 0.7
var limbs: int = 13
## Winkel der untersten und obersten Äste zur Senkrechten.
var low_angle: float = 1.35
var high_angle: float = 0.45
## Krümmung der Äste nach oben, negativ hängt.
var limb_curve: float = 0.35
var branch_spacing: float = 0.55
var spray_spacing: float = 0.45
## Kantenlänge der Zweigkarten und ihr Durchhang.
var spray_size: float = 1.5
var spray_droop: float = 0.2
## Dünne Ruten hängen senkrecht von den Ästen (Birke).
var has_hanging_twigs: bool = false
var sprig: StringName
var bark: StringName
## Farbe ferner Kronen im geschlossenen Kronendach.
var is_deciduous: bool = true


static func all() -> Array[TreeSpecies]:
	return _all


static func of(species: Id) -> TreeSpecies:
	return all()[species]


## Fortlaufende Nummer eines Exemplars; bestimmt Mesh und Fernbild.
static func kind_of(species: Id, variant: int) -> int:
	return species * VARIANTS + variant


static func kind_count() -> int:
	return Id.size() * VARIANTS


static func species_of(kind: int) -> Id:
	return floori(kind / float(VARIANTS)) as Id


## Umkreis samt überstehendem Laub.
func reach() -> float:
	return crown_radius + spray_size * 0.55


static func _create_all() -> Array[TreeSpecies]:
	return [
		_oak(), _beech(), _birch(), _spruce(), _fruit(), _bush(), _linden(), _flowering(), _thuja()
	]


static func _create(
	p_id: Id, p_height: float, radius: float, start: float, p_sprig: StringName, p_bark: StringName
) -> TreeSpecies:
	var species: TreeSpecies = TreeSpecies.new()
	species.id = p_id
	species.height = p_height
	species.crown_radius = radius
	species.crown_start = start
	species.sprig = p_sprig
	species.bark = p_bark
	return species


static func _oak() -> TreeSpecies:
	var species: TreeSpecies = _create(
		Id.OAK, 14.0, 4.9, 0.2, SurfaceRecipes.SPRIG_OAK, SurfaceRecipes.BARK_OAK
	)
	species.trunk_radius = 0.38
	species.leader = 0.42
	species.limbs = 15
	species.low_angle = 1.45
	species.high_angle = 0.35
	species.limb_curve = 0.3
	return species


static func _beech() -> TreeSpecies:
	var species: TreeSpecies = _create(
		Id.BEECH, 19.0, 4.0, 0.28, SurfaceRecipes.SPRIG_BEECH, SurfaceRecipes.BARK_BEECH
	)
	species.trunk_radius = 0.31
	species.leader = 0.75
	species.limbs = 17
	species.low_angle = 1.2
	species.high_angle = 0.4
	species.spray_size = 1.6
	return species


static func _birch() -> TreeSpecies:
	var species: TreeSpecies = _create(
		Id.BIRCH, 14.5, 2.5, 0.2, SurfaceRecipes.SPRIG_BIRCH, SurfaceRecipes.BARK_BIRCH
	)
	species.trunk_radius = 0.16
	species.leader = 0.96
	species.limbs = 20
	species.low_angle = 1.0
	species.high_angle = 0.4
	species.limb_curve = -0.35
	species.branch_spacing = 0.42
	species.spray_spacing = 0.27
	species.spray_size = 1.15
	species.has_hanging_twigs = true
	return species


static func _spruce() -> TreeSpecies:
	var species: TreeSpecies = _create(
		Id.SPRUCE, 21.0, 2.9, 0.08, SurfaceRecipes.SPRIG_SPRUCE, SurfaceRecipes.BARK_SPRUCE
	)
	species.habit = Habit.CONIFER
	species.trunk_radius = 0.24
	species.spray_size = 1.35
	species.is_deciduous = false
	return species


static func _fruit() -> TreeSpecies:
	var species: TreeSpecies = _create(
		Id.FRUIT, 5.4, 2.1, 0.26, SurfaceRecipes.SPRIG_FRUIT, SurfaceRecipes.BARK_OAK
	)
	species.trunk_radius = 0.13
	species.leader = 0.25
	species.limbs = 9
	species.low_angle = 1.3
	species.branch_spacing = 0.38
	species.spray_spacing = 0.34
	species.spray_size = 0.85
	return species


static func _bush() -> TreeSpecies:
	var species: TreeSpecies = _create(
		Id.BUSH, 2.0, 1.05, 0.0, SurfaceRecipes.SPRIG_BUSH, SurfaceRecipes.BARK_BEECH
	)
	species.habit = Habit.SHRUB
	species.trunk_radius = 0.022
	species.limbs = 9
	species.spray_size = 0.75
	species.spray_droop = 0.25
	return species


static func _linden() -> TreeSpecies:
	var species: TreeSpecies = _create(
		Id.LINDEN, 12.0, 4.0, 0.2, SurfaceRecipes.SPRIG_LINDEN, SurfaceRecipes.BARK_OAK
	)
	species.trunk_radius = 0.27
	species.leader = 0.6
	species.limbs = 17
	species.low_angle = 1.3
	species.high_angle = 0.3
	species.limb_curve = 0.45
	species.branch_spacing = 0.5
	species.spray_size = 1.35
	return species


static func _flowering() -> TreeSpecies:
	var species: TreeSpecies = _create(
		Id.FLOWERING, 1.4, 0.8, 0.0, SurfaceRecipes.SPRIG_FLOWERING, SurfaceRecipes.BARK_BEECH
	)
	species.habit = Habit.SHRUB
	species.trunk_radius = 0.016
	species.limbs = 8
	species.spray_size = 0.6
	return species


static func _thuja() -> TreeSpecies:
	var species: TreeSpecies = _create(
		Id.THUJA, 3.6, 0.55, 0.0, SurfaceRecipes.SPRIG_THUJA, SurfaceRecipes.BARK_SPRUCE
	)
	species.habit = Habit.COLUMN
	species.trunk_radius = 0.06
	species.spray_size = 0.6
	species.spray_droop = 0.0
	species.is_deciduous = false
	return species
