class_name TreeSpecies
extends RefCounted
## Wuchsform und Farben einer Pflanzenart.

enum Id { OAK, BEECH, BIRCH, SPRUCE, FRUIT, BUSH }
enum Leaf { BROAD, SMALL, NEEDLE }

var id: Id
var height: float = 14.0
## Kronenansatz als Anteil der Höhe.
var crown_start: float = 0.25
var crown_radius: float = 4.5
var trunk_radius: float = 0.28
var branches: int = 10
var leaf: Leaf = Leaf.BROAD
var card_size: float = 1.7
var cards: int = 230
var tint: Color = Color(0.3, 0.4, 0.16)
var bark: Color = Color(0.32, 0.28, 0.24)
var has_bands: bool = false


static func all() -> Array[TreeSpecies]:
	return [_oak(), _beech(), _birch(), _spruce(), _fruit(), _bush()]


static func _create(p_id: Id, p_height: float, radius: float, start: float) -> TreeSpecies:
	var species: TreeSpecies = TreeSpecies.new()
	species.id = p_id
	species.height = p_height
	species.crown_radius = radius
	species.crown_start = start
	return species


static func _oak() -> TreeSpecies:
	var species: TreeSpecies = _create(Id.OAK, 14.0, 5.2, 0.22)
	species.trunk_radius = 0.36
	species.branches = 12
	species.cards = 260
	species.card_size = 1.9
	species.tint = Color(0.33, 0.4, 0.17)
	return species


static func _beech() -> TreeSpecies:
	var species: TreeSpecies = _create(Id.BEECH, 19.0, 4.3, 0.3)
	species.trunk_radius = 0.3
	species.branches = 13
	species.cards = 260
	species.card_size = 1.9
	species.tint = Color(0.31, 0.42, 0.18)
	species.bark = Color(0.4, 0.38, 0.35)
	return species


static func _birch() -> TreeSpecies:
	var species: TreeSpecies = _create(Id.BIRCH, 14.5, 2.9, 0.24)
	species.trunk_radius = 0.17
	species.branches = 12
	species.leaf = Leaf.SMALL
	species.cards = 190
	species.card_size = 1.45
	species.tint = Color(0.42, 0.49, 0.22)
	species.bark = Color(0.8, 0.78, 0.74)
	species.has_bands = true
	return species


static func _spruce() -> TreeSpecies:
	var species: TreeSpecies = _create(Id.SPRUCE, 21.0, 3.1, 0.12)
	species.trunk_radius = 0.24
	species.leaf = Leaf.NEEDLE
	species.tint = Color(0.19, 0.27, 0.15)
	species.bark = Color(0.3, 0.24, 0.2)
	return species


static func _fruit() -> TreeSpecies:
	var species: TreeSpecies = _create(Id.FRUIT, 5.6, 2.3, 0.28)
	species.trunk_radius = 0.13
	species.branches = 8
	species.cards = 130
	species.card_size = 1.05
	species.tint = Color(0.35, 0.44, 0.2)
	return species


static func _bush() -> TreeSpecies:
	var species: TreeSpecies = _create(Id.BUSH, 1.9, 1.15, 0.02)
	species.trunk_radius = 0.03
	species.branches = 5
	species.leaf = Leaf.SMALL
	species.cards = 170
	species.card_size = 0.46
	species.tint = Color(0.31, 0.39, 0.17)
	return species
