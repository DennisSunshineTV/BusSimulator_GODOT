class_name PartPlan
extends RefCounted
## Teileliste für freigestellte Pflanzenbilder. Unterklassen lassen die Pflanze wachsen,
## gezeichnet wird sie von [code]sprig.glsl[/code].
##
## Der Fuß liegt am unteren Rand der quadratischen Kachel. Alle Maße in Metern.

## Werte entsprechen den Arten in sprig.glsl.
enum Shape { TWIG, OVAL, LOBED, SERRATED, HEART, NEEDLES, BLOSSOM, SCALES, BLADE, PINNA }

const FLOATS_PER_PART: int = 12
## Mischwert für vertrocknete Teile.
const DRY: float = 2.0
const _UP: float = -PI * 0.5
const _RIM: float = 0.006

## Kantenlänge der Kachel.
var size: float = 1.2

var parts: PackedFloat32Array = []

var _random: RandomNumberGenerator = RandomNumberGenerator.new()


## [param tilt] und [param mix_value] bedeuten je nach Art Verschiedenes, siehe sprig.glsl.
func _add(
	shape: Shape, from: Vector2, to: Vector2, half_width: float, height: float, tilt: Vector2,
	light: float, mix_value: float
) -> void:
	parts.append_array([
		from.x, from.y, to.x, to.y, half_width, height, float(shape), _random.randf(),
		tilt.x, tilt.y, light, mix_value
	])


func _is_inside(place: Vector2) -> bool:
	return Rect2(Vector2.ZERO, Vector2(size, size)).grow(-_RIM).has_point(place)
