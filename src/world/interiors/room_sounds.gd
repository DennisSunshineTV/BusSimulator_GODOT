class_name RoomSounds
extends Node3D
## Geräusche eines begehbaren Raums: Tür, Kühlung oder Lüftung, Gespräche und die Kasse.

const SOUNDS: Array[StringName] = [
	SoundLibrary.SLIDING_OPEN, SoundLibrary.SLIDING_CLOSE, SoundLibrary.HINGED_OPEN, SoundLibrary.HINGED_CLOSE,
	SoundLibrary.SHOP_BELL, SoundLibrary.FRIDGES, SoundLibrary.VENTILATION, SoundLibrary.SCANNER, SoundLibrary.MURMUR,
	SoundLibrary.STEP_INSIDE,
]
const _HUM_LEVEL: float = 0.35
const _MURMUR_LEVEL: float = 0.34
## Ab so vielen Menschen wird das Gemurmel nicht mehr lauter.
const _FULL: float = 14.0

var _plan: InteriorPlan
var _hum: SoundSource
var _murmur: SoundSource
var _opening: SoundSource
var _closing: SoundSource
var _bell: SoundSource
var _scanner: SoundSource
var _next_scan: float = 1.0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


static func create(plan: InteriorPlan, door: RoomDoor) -> RoomSounds:
	var node: RoomSounds = RoomSounds.new()
	node.name = "RoomSounds"
	node._plan = plan
	var is_market: bool = plan.kind == InteriorPlan.Kind.MARKET
	var depth: float = plan.extent().end.y
	node._hum = SoundSource.create(
		node, Vector3(0.0, 2.0, -depth * (0.8 if is_market else 0.5)),
		SoundLibrary.FRIDGES if is_market or plan.kind == InteriorPlan.Kind.BAKERY else SoundLibrary.VENTILATION,
		SoundMixer.ROOMS, 6.0
	)
	node._murmur = SoundSource.create(node, Vector3(0.0, 1.6, -depth * 0.5), SoundLibrary.MURMUR, SoundMixer.ROOMS, 5.0)
	var is_sliding: bool = door.style != RoomDoor.Style.HINGED
	var at: Vector3 = Vector3(0.0, 2.0, -0.2)
	node._opening = SoundSource.create(
		node, at, SoundLibrary.SLIDING_OPEN if is_sliding else SoundLibrary.HINGED_OPEN, SoundMixer.DOORWAYS, 2.5
	)
	node._closing = SoundSource.create(
		node, at, SoundLibrary.SLIDING_CLOSE if is_sliding else SoundLibrary.HINGED_CLOSE, SoundMixer.DOORWAYS, 2.5
	)
	if plan.kind in [InteriorPlan.Kind.RETAIL, InteriorPlan.Kind.BAKERY, InteriorPlan.Kind.SALON]:
		node._bell = SoundSource.create(node, at, SoundLibrary.SHOP_BELL, SoundMixer.ROOMS, 3.0)
	if is_market:
		node._scanner = SoundSource.create(node, Vector3(3.0, 1.0, -2.5), SoundLibrary.SCANNER, SoundMixer.ROOMS, 2.0)
	door.moved.connect(node._on_door_moved)
	return node


func _on_door_moved(is_opening: bool) -> void:
	(_opening if is_opening else _closing).strike(0.4, _random.randf_range(0.97, 1.03))


## Der Fahrer tritt ein.
func greet() -> void:
	if _bell != null:
		_bell.strike(0.4)


func advance(delta: float, people: int) -> void:
	_hum.hold(_HUM_LEVEL)
	_murmur.hold(_MURMUR_LEVEL * sqrt(clampf((people - 1) / _FULL, 0.0, 1.0)))
	if _scanner == null:
		return
	_next_scan -= delta
	if _next_scan <= 0.0:
		# Waren kommen in kurzen Folgen über den Scanner, dazwischen wird bezahlt.
		_next_scan = _random.randf_range(0.9, 2.4) if _random.randf() < 0.88 else _random.randf_range(9.0, 20.0)
		_scanner.strike(0.28)
