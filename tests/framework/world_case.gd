class_name WorldCase
extends TestCase
## Grundlage der Fahrtests in der echten Welt: stellt einen Bus auf die Straße und beobachtet ihn.

var _fixture: WorldFixture
var _drive: BusDrive


func _setup(which: BusSpec.Id, start: GameSession.StartPoint) -> void:
	_fixture = await WorldFixture.shared(get_tree())
	GameSession.bus = which
	GameSession.mode = GameSession.Mode.FREE
	GameSession.start = start
	_drive = await _fixture.create_drive(self)
	await _wait_for_ground()


func _wait_for_ground() -> void:
	await check_eventually(_drive.is_ready_to_drive, 60.0, "Kollision geladen")


func _seconds(duration: float) -> void:
	for _step: int in roundi(duration * 120.0):
		await get_tree().physics_frame


## Name des ersten Bauwerks, das ein Wagenteil berührt; leer, wenn der Bus frei steht.
func _collision_place() -> String:
	for section: BusSection in _drive.bus.sections:
		for node: Node in section.find_children("*", "CollisionShape3D", true, false):
			var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
			query.shape = (node as CollisionShape3D).shape
			query.transform = (node as CollisionShape3D).global_transform
			query.collision_mask = 4
			var points: Array[Vector3] = section.get_world_3d().direct_space_state.collide_shape(query, 1)
			if not points.is_empty():
				return "%s bei %s" % [section.name, points[0].snappedf(0.1)]
	return ""


## Orte aller Räder, die gerade nicht auf der Fahrbahn stehen.
func _wheels_off_road() -> PackedStringArray:
	var result: PackedStringArray = []
	for section: BusSection in _drive.bus.sections:
		for wheel: BusWheel in section.wheels:
			if not wheel.is_on_road:
				var place: Vector3 = section.global_transform * wheel.mount
				result.append("(%.0f, %.0f)" % [place.x, place.z])
	return result
