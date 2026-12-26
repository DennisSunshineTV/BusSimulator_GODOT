class_name RoomPeople
extends Node3D
## Personal und Kundschaft in einem Raum. Die meisten bleiben an ihrem Platz, einige gehen durch
## die Gänge und bleiben vor den Regalen stehen.


class Guest:
	extends RefCounted
	var spot: InteriorCanvas.Spot
	var number: int
	var person: Person
	var body: AnimatableBody3D
	var place: Vector3
	var yaw: float
	var is_returning: bool = false
	var pause: float = 0.0


const _MOST: int = InteriorMaterials.MOST_PEOPLE - 1
const _TURN_RATE: float = 5.0
## So nah lässt jemand den Fahrer nicht an sich heran, ohne stehen zu bleiben.
const _POLITE: float = 1.0
const _BODY_RADIUS: float = 0.24

var _plan: InteriorPlan
var _style: RoomStyle
var _cast: RoomCast
var _guests: Array[Guest] = []
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


static func create(
	plan: InteriorPlan, style: RoomStyle, spots: Array[InteriorCanvas.Spot], cast: RoomCast
) -> RoomPeople:
	var node: RoomPeople = RoomPeople.new()
	node.name = "RoomPeople"
	node._plan = plan
	node._style = style
	node._cast = cast
	node._random.seed = plan.seed_value + 3
	var order: Array[InteriorCanvas.Spot] = spots.filter(func(spot: InteriorCanvas.Spot) -> bool: return spot.is_staff)
	order.append_array(spots.filter(func(spot: InteriorCanvas.Spot) -> bool: return not spot.is_staff))
	for spot: InteriorCanvas.Spot in order.slice(0, _MOST):
		var guest: Guest = Guest.new()
		guest.spot = spot
		guest.number = node._random.randi_range(0, 9999)
		guest.place = spot.place.origin
		guest.yaw = spot.place.basis.get_euler().y
		guest.pause = node._random.randf_range(0.0, 6.0)
		node._guests.append(guest)
	return node


func count() -> int:
	return _guests.size()


func _enter(guest: Guest, model: PersonModel) -> void:
	guest.person = Person.create(model)
	guest.person.is_inside = true
	for part: MeshInstance3D in guest.person.find_children("*", "MeshInstance3D", true, false) as Array[Node]:
		part.layers = RenderLayers.ROOM
	add_child(guest.person)
	guest.body = AnimatableBody3D.new()
	guest.body.sync_to_physics = false
	guest.body.collision_layer = RoomCollision.LAYER
	guest.body.collision_mask = 0
	var shape: CollisionShape3D = CollisionShape3D.new()
	var round_shape: CylinderShape3D = CylinderShape3D.new()
	round_shape.radius = _BODY_RADIUS
	round_shape.height = 1.7
	shape.shape = round_shape
	shape.position.y = 0.85
	guest.body.add_child(shape)
	add_child(guest.body)
	guest.person.play(PersonClips.SIT if guest.spot.is_seated else PersonClips.IDLE, 0.0)
	_place(guest)


func _place(guest: Guest) -> void:
	guest.person.transform = Transform3D(Basis(Vector3.UP, guest.yaw), guest.place)
	guest.body.position = guest.place


func advance(delta: float, visitor: Vector3) -> void:
	var local: Vector3 = global_transform.affine_inverse() * visitor
	for guest: Guest in _guests:
		if guest.person == null:
			var model: PersonModel = (
				_cast.staff(guest.number, _style.accent, _is_casual()) if guest.spot.is_staff else _cast.customer(guest.number)
			)
			if model != null:
				_enter(guest, model)
			continue
		if guest.spot.goal != Vector3.INF:
			_stroll(guest, delta, local)
		guest.person.animate(delta, guest.place.distance_to(local), true)


func _is_casual() -> bool:
	return _plan.kind not in [InteriorPlan.Kind.BANK, InteriorPlan.Kind.OFFICE, InteriorPlan.Kind.GASTRO]


## Geht zwischen den beiden Enden des Gangs und hält unterwegs an.
func _stroll(guest: Guest, delta: float, visitor: Vector3) -> void:
	var target: Vector3 = guest.spot.place.origin if guest.is_returning else guest.spot.goal
	var way: Vector3 = target - guest.place
	guest.pause -= delta
	var ahead: Vector3 = visitor - guest.place
	var is_blocked: bool = ahead.length() < _POLITE and ahead.dot(way) > 0.0
	if guest.pause > 0.0 or is_blocked:
		guest.person.play(PersonClips.IDLE)
		if not is_blocked:
			# Beim Halten zum Regal schauen.
			var shelf: float = atan2(-way.x, -way.z) + (PI * 0.5 if guest.number % 2 == 0 else -PI * 0.5)
			guest.yaw = lerp_angle(guest.yaw, shelf, 1.0 - exp(-_TURN_RATE * delta))
			_place(guest)
		return
	var speed: float = guest.person.model.clips.walk_speed * 0.72
	guest.person.play(PersonClips.WALK, 0.3, 0.72)
	guest.yaw = lerp_angle(guest.yaw, atan2(-way.x, -way.z), 1.0 - exp(-_TURN_RATE * delta))
	guest.place = guest.place.move_toward(target, speed * delta)
	if guest.place.distance_to(target) < 0.02:
		guest.is_returning = not guest.is_returning
		guest.pause = _random.randf_range(2.0, 6.0)
	elif _random.randf() < delta * 0.22:
		guest.pause = _random.randf_range(3.0, 9.0)
	_place(guest)


## Ort und Stärke der Schatten unter allen Menschen, [param visitor] eingeschlossen.
func shadows(visitor: Vector3) -> PackedVector3Array:
	const DARKNESS: float = 0.55
	var result: PackedVector3Array = [Vector3(visitor.x, visitor.z, DARKNESS)]
	for guest: Guest in _guests:
		if guest.person != null:
			result.append(Vector3(guest.place.x, guest.place.z, DARKNESS))
	result.resize(InteriorMaterials.MOST_PEOPLE)
	return result
