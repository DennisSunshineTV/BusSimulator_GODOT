class_name InteriorStage
extends Node3D
## Hält den Raum des Geschäfts bereit, vor dem oder in dem der Fahrer steht.
##
## Es gibt immer nur einen Raum. Er entsteht im Hintergrund, sobald der Fahrer zu Fuß in die Nähe
## kommt, und verschwindet, wenn er weitergeht.

## Ein Raum ist da oder wurde betreten beziehungsweise verlassen.
signal opened(interior: Interior)
signal entered(interior: Interior)
signal left

const _REACH: float = 38.0
const _RELEASE: float = 50.0
## Die Klänge der Geschäfte entstehen nach allem, was zum Fahren nötig ist.
const _SOUND_PRIORITY: float = 5000.0
## Der Spieler steht davor, also vor allen Kacheln in der Ferne.
const _PRIORITY: float = -1000.0
const _SEARCH_SECONDS: float = 0.3
## So viel näher muss ein anderes Geschäft liegen, um den Raum abzulösen.
const _ADVANTAGE: float = 6.0

var current: Interior
var is_inside: bool = false

var _world: WorldData
var _index: WorldIndex
var _cuts: InteriorCuts
var _cast: RoomCast = RoomCast.new()
var _wait: float = 0.0
## Gebäude, dessen Raum gerade entsteht.
var _pending: BuildingData
## Eingänge schon betrachteter Gebäude; ohne begehbaren Raum [constant Vector3.INF].
var _entrances: Dictionary[BuildingData, Vector3] = {}


static func create(world: WorldData, index: WorldIndex) -> InteriorStage:
	var stage: InteriorStage = InteriorStage.new()
	stage.name = "InteriorStage"
	stage._world = world
	stage._index = index
	stage._cuts = InteriorCuts.new()
	SoundLibrary.request(RoomSounds.SOUNDS, _SOUND_PRIORITY)
	return stage


## Muss in jedem Bild laufen, solange der Fahrer zu Fuß unterwegs ist.
func follow(delta: float, visitor: Vector3) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = _SEARCH_SECONDS
		_search(visitor)
		if current != null:
			_cuts.refresh(get_tree())
	if current == null:
		return
	current.advance(delta, visitor)
	SoundMixer.set_room(1.0 if is_inside else 0.0, current.door.share)
	var is_now_inside: bool = current.contains(visitor)
	if is_now_inside != is_inside:
		is_inside = is_now_inside
		if is_inside:
			if current.sounds != null:
				current.sounds.greet()
			entered.emit(current)
		else:
			left.emit()


## Räumt alles weg, wenn der Fahrer wieder im Bus sitzt.
func clear() -> void:
	_pending = null
	_wait = 0.0
	_release()


func _release() -> void:
	if current == null:
		return
	if is_inside:
		is_inside = false
		left.emit()
	SoundMixer.set_room(0.0, 0.0)
	_cuts.close()
	current.queue_free()
	current = null


func _search(visitor: Vector3) -> void:
	if is_inside or _pending != null:
		return
	var nearest: BuildingData = null
	var best: float = _REACH
	if current != null:
		var distance: float = current.plan.frame.origin.distance_to(visitor)
		if distance > _RELEASE:
			_release()
		else:
			# Bei eng benachbarten Türen zählt das Verhältnis, sonst käme die zweite nie an die Reihe.
			best = minf(best, maxf(distance - _ADVANTAGE, distance * 0.5))
	var here: Vector2 = Vector2(visitor.x, visitor.z)
	for building: BuildingData in _index.buildings_in(Rect2(here, Vector2.ZERO).grow(_REACH)):
		if not InteriorPlan.is_enterable(building) or current != null and current.plan.building == building:
			continue
		var distance: float = _entrance_of(building).distance_to(visitor)
		if distance < best:
			best = distance
			nearest = building
	if nearest != null:
		_order(nearest)


func _entrance_of(building: BuildingData) -> Vector3:
	if not _entrances.has(building):
		var plan: InteriorPlan = InteriorPlan.create(building, _world, _index)
		_entrances[building] = Vector3.INF if plan == null else plan.frame.origin
	return _entrances[building]


func _order(building: BuildingData) -> void:
	_pending = building
	Jobs.submit(
		Interior.draft.bind(building, _world, _index),
		func(result: Interior.Draft) -> void:
			if _pending != building:
				return
			_pending = null
			# Wer inzwischen in einem Laden steht, behält ihn.
			if result == null or is_inside:
				return
			_release()
			current = Interior.create(result, _cast)
			add_child(current)
			_cuts.open(result.plan)
			_cuts.refresh(get_tree())
			opened.emit(current),
		_PRIORITY
	)


## Ob an diesem Ort statt Gelände und Außenwänden der Raum mit seiner Tür gilt.
func takes_over(place: Vector3) -> bool:
	if current == null:
		return false
	if current.contains(place):
		return true
	var local: Vector3 = current.plan.frame.affine_inverse() * place
	return (
		absf(local.x) < current.plan.door.width() * 0.5 + 0.1 and local.z > -InteriorPlan.WALL - 0.1
		and local.z < maxf(InteriorPlan.PIT, 0.62) and absf(local.y) < 1.2
	)
