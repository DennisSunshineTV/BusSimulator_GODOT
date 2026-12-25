class_name WorldBorder
extends StaticBody3D
## Unsichtbare Wände rund um das Spielgebiet: Dahinter gibt es keinen festen Boden.

const _THICKNESS: float = 40.0
const _HEIGHT: float = 4000.0

var _area: Rect2


static func create(area: Rect2) -> WorldBorder:
	var border: WorldBorder = WorldBorder.new()
	border.name = "Weltrand"
	border._area = area
	border.collision_layer = CollisionLayer.STRUCTURE
	border.collision_mask = 0
	var middle: Vector2 = area.get_center()
	var beside: Vector2 = area.size * 0.5 + Vector2.ONE * _THICKNESS * 0.5
	for side: float in [-1.0, 1.0] as Array[float]:
		border._add_wall(
			middle + Vector2(beside.x * side, 0.0), Vector2(_THICKNESS, area.size.y + _THICKNESS * 2.0)
		)
		border._add_wall(middle + Vector2(0.0, beside.y * side), Vector2(area.size.x, _THICKNESS))
	return border


func _add_wall(center: Vector2, size: Vector2) -> void:
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(size.x, _HEIGHT, size.y)
	var node: CollisionShape3D = CollisionShape3D.new()
	node.shape = shape
	node.position = Vector3(center.x, 0.0, center.y)
	add_child(node)


## Abstand zur nächsten Wand, solange der Ort im Spielgebiet liegt.
func distance_to(place: Vector2) -> float:
	var before: Vector2 = place - _area.position
	var behind: Vector2 = _area.end - place
	return minf(minf(before.x, before.y), minf(behind.x, behind.y))
