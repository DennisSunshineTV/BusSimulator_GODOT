class_name BodyShape
extends RefCounted
## Form des Wagenkastens: Querschnitt über die Höhe und Rundung von Front und Heck.

const HALF_WIDTH: float = BusSpec.WIDTH * 0.5
const BOTTOM: float = 0.3
## Abstand der Innenverkleidung zur Außenhaut.
const LINING: float = 0.055
const _SKIRT_TOP: float = 0.55
const _ROOF_ROWS: int = 7

var roof: float
var roof_radius: float
var front_depth: float
var front_power: float
var front_lean: float
## Tief genug, damit die Dachkante um die Ecke passt.
var rear_depth: float = 0.28
var rear_power: float = 3.0
var rear_lean: float = 0.02


func _init(spec: BusSpec) -> void:
	if spec.id == BusSpec.Id.COACH:
		roof = spec.height - 0.15
		rear_depth = 0.36
		roof_radius = 0.34
		front_depth = 0.62
		front_power = 3.0
		front_lean = 0.2
	else:
		roof = spec.height - 0.26
		roof_radius = 0.24
		front_depth = 0.42
		front_power = 3.6
		front_lean = 0.075


## Einzug der Außenhaut gegenüber der größten Breite.
func inset(y: float) -> float:
	var result: float = 0.02 * maxf(0.0, y - 1.0)
	result += 0.6 * pow(maxf(0.0, _SKIRT_TOP - y), 2.0)
	var into_roof: float = clampf(y - (roof - roof_radius), 0.0, roof_radius)
	return result + roof_radius - sqrt(roof_radius * roof_radius - into_roof * into_roof)


func lean(y: float, is_front: bool) -> float:
	if is_front:
		return front_lean * maxf(0.0, y - 0.95) + 0.35 * pow(maxf(0.0, 0.5 - y), 2.0)
	return rear_lean * maxf(0.0, y - 1.0)


## Höhen, an denen die Form gekrümmt ist.
func rows() -> PackedFloat32Array:
	var result: PackedFloat32Array = [BOTTOM, 0.38, 0.46, _SKIRT_TOP, 0.95, 1.0]
	for row: int in _ROOF_ROWS + 1:
		result.append(roof - roof_radius + roof_radius * sin(PI * 0.5 * row / _ROOF_ROWS))
	return result
